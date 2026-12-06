# Helper do My Jarvis Wallpaper. Coleta as métricas e serve a amostra mais recente em /stats.
# A opção -Once imprime uma amostra JSON no terminal e encerra.
param(
  [switch]$Once,
  [ValidateRange(1, 60)][int]$Interval = 2,
  [ValidateRange(1024, 65535)][int]$Port = 47811,
  [string]$KeyFile = (Join-Path (Split-Path -Parent $PSScriptRoot) 'pairing.key')
)

$helperRoot = Split-Path -Parent $PSScriptRoot
$pairingKey = $null
if (-not $Once) {
  if (-not (Test-Path -LiteralPath $KeyFile -PathType Leaf)) {
    throw 'Chave local ausente. Execute scripts/Key-Gen.ps1 antes de iniciar o helper.'

  }
  $pairingKey = [IO.File]::ReadAllText($KeyFile).Trim()
  if ($pairingKey -cnotmatch '^[a-f0-9]{64}$') {
    throw 'Formato da chave local inválido.'

  }
}

$ErrorActionPreference = 'Continue'

$nativeTelemetryAvailable = $false

try {
  Add-Type -AssemblyName System.Windows.Forms -ErrorAction Stop
  if (-not ('JarvisNativeTelemetry' -as [type])) {
    Add-Type -Path (Join-Path $helperRoot 'infraestrutura\TelemetriaNativa.cs') -ErrorAction Stop | Out-Null

  }
  $nativeTelemetryAvailable = $true
}
catch {
  $nativeTelemetryError = $_
}

# O log fica ao lado do helper e é reiniciado ao passar de 200 KB.
$logFile = Join-Path $helperRoot 'helper.log'
function Write-Log([string]$msg) {
  try {
    if ((Test-Path $logFile) -and (Get-Item $logFile).Length -gt 200KB) {
      Remove-Item $logFile -Force
    }
    Add-Content -Path $logFile -Value "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') $msg"

  }
  catch {

  }
}
$lastProviderFailure = @{

}
function Write-ProviderFailure([string]$Source, $Failure) {
  $now = [DateTime]::UtcNow
  if ($lastProviderFailure.ContainsKey($Source) -and ($now - $lastProviderFailure[$Source]).TotalMinutes -lt 5) {
    return
  }
  $lastProviderFailure[$Source] = $now
  Write-Log ("Coleta indisponivel: {0} ({1})" -f $Source, $Failure.Exception.GetType().Name)
}
if ($nativeTelemetryError) {
  Write-ProviderFailure 'Telemetria nativa' $nativeTelemetryError
}

# Falhas de um provedor não interrompem os demais. A ausência permanece nula no contrato.
function Read-Metric([string]$Source, [scriptblock]$Read) {
  try {
    & $Read
  }
  catch {
    Write-ProviderFailure $Source $_
  }
}

# O mutex impede duas instâncias contínuas. Se o processo anterior caiu, a instância nova assume.
$mutex = New-Object System.Threading.Mutex($false, 'Global\MyJarvisWallpaperHelper')
$owned = $false
try {
  $owned = $mutex.WaitOne(0)
}
catch [System.Threading.AbandonedMutexException] {
  $owned = $true
}
if (-not $Once -and -not $owned) {
  exit 23
}

. (Join-Path $helperRoot 'infraestrutura\HttpLocal.ps1')
$httpState = [hashtable]::Synchronized(@{
    Body = ''
    RefreshMonitors = $false
    LastSampleUtc = [DateTime]::UtcNow
  })
$http = $null
if (-not $Once) {
  $http = Start-MetricsHttp -Port $Port -PairingKey $pairingKey -State $httpState -StallSeconds ([Math]::Max(45, $Interval * 3)) -LogFile $logFile
}

# ---------- Informações de hardware lidas na inicialização ----------
$osInfo = Get-CimInstance Win32_OperatingSystem -OperationTimeoutSec 3
$osName = ($osInfo.Caption -replace '^Microsoft\s+', '').Trim()
$processors = @(Get-CimInstance Win32_Processor -OperationTimeoutSec 3)
$cpuName = ((($processors | Select-Object -First 1).Name) -replace '\s+', ' ').Trim()
$gpuName = (Get-CimInstance Win32_VideoController -OperationTimeoutSec 3 |
  Where-Object {
  $_.Name -notmatch 'Basic|Virtual|Remote|Parsec|Meta|Mirror'
} |
  Select-Object -First 1).Name
$nvidiaSmi = (Get-Command nvidia-smi.exe -ErrorAction SilentlyContinue | Select-Object -First 1).Source
$cores = [int]($processors | Measure-Object NumberOfLogicalProcessors -Sum).Sum
# SMBIOS, tipo 17. Leia os módulos uma vez, junto com os demais dados de hardware.
$memoryTypeNames = @{
  0x12 = 'DDR'
  0x13 = 'DDR2'
  0x18 = 'DDR3'
  0x1A = 'DDR4'
  0x22 = 'DDR5'
  0x1B = 'LPDDR'
  0x1C = 'LPDDR2'
  0x1D = 'LPDDR3'
  0x1E = 'LPDDR4'
  0x23 = 'LPDDR5'
}
$memory = @(Get-CimInstance Win32_PhysicalMemory -Property Capacity, SMBIOSMemoryType -OperationTimeoutSec 3 |
  Where-Object Capacity -gt 0)
$ramInstalled = [double]($memory | Measure-Object Capacity -Sum).Sum
$memoryTypes = @($memory | ForEach-Object {
    [int]$_.SMBIOSMemoryType
  } | Sort-Object -Unique)
$ramType = $null
if ($memoryTypes.Count -gt 0 -and @($memoryTypes | Where-Object {
      -not $memoryTypeNames.ContainsKey($_)
  }).Count -eq 0) {
  $ramType = ($memoryTypes | ForEach-Object {
      $memoryTypeNames[$_]
  }) -join ' / '
}

. (Join-Path $helperRoot 'infraestrutura\ProvedoresMetricas.ps1')
# O estado da coleta pertence ao coordenador; adaptadores recebem dependências.
$registrarFalhaProvedor = { param($origem, $falha) Write-ProviderFailure $origem $falha }
$estadoColeta = @{
  Monitores = @(Get-DisplayList -NativeTelemetryAvailable $nativeTelemetryAvailable -OnFailure $registrarFalhaProvedor)
}
$prevRx = $null
$prevTx = $null
$prevT = $null
$previousProcessSamples = @{

}
$previousProcessSampleAt = $null
$processTopLimit = 4
$nextGpuSample = [DateTime]::MinValue
$gpuTelemetry = $null
$cpuTemperature = $null
$cpuTemperatureSource = $null
$runs = 0

while ($true) {
  if ($http -and $http.Operation.IsCompleted) {
    Write-Log "Servidor de métricas interrompido na porta $Port. O lançador tentará novamente."
    $http.Worker.Dispose()
    exit 1
  }
  if ($httpState.RefreshMonitors) {
    $httpState.RefreshMonitors = $false
    $estadoColeta.Monitores = @(Get-DisplayList -NativeTelemetryAvailable $nativeTelemetryAvailable -OnFailure $registrarFalhaProvedor)
  }
  $now = Get-Date
  # O contador total de CPU usa nomes de classe independentes do idioma do Windows.
  $cpu = Read-Metric "CPU" {
    (Get-CimInstance Win32_PerfFormattedData_PerfOS_Processor -Filter "Name='_Total'" -OperationTimeoutSec 3 -ErrorAction Stop).PercentProcessorTime
  }

  # RAM disponível ao Windows e memória livre.
  $os = Read-Metric "RAM" {
    Get-CimInstance Win32_OperatingSystem -OperationTimeoutSec 3 -ErrorAction Stop
  }
  $ramTot = $null
  $ramUsed = $null
  if ($os -and $os.TotalVisibleMemorySize -gt 0) {
    $ramTot = [double]$os.TotalVisibleMemorySize * 1KB
    $ramFree = [double]$os.FreePhysicalMemory * 1KB
    # O total em bytes pode exceder Int32. Use a sobrecarga Double do Windows PowerShell.
    $ramUsed = [math]::Max(0.0, $ramTot - $ramFree)

  }

  # GPU: uso dos motores 3D exposto pelos contadores do Windows.
  $gpu = $null
  $eng = @(Read-Metric 'GPU 3D' {
      Get-CimInstance Win32_PerfFormattedData_GPUPerformanceCounters_GPUEngine -Filter "Name LIKE '%engtype_3D%'" -OperationTimeoutSec 3 -ErrorAction Stop
  })
  if ($eng) {
    $gpu = [math]::Min(100, ($eng | Measure-Object UtilizationPercentage -Sum).Sum)
  }
  if ($now -ge $nextGpuSample) {
    $gpuTelemetry = Get-NvidiaTelemetry -expectedName $gpuName -Executable $nvidiaSmi -OnFailure $registrarFalhaProvedor
    $cpuTemperature = Read-Metric 'Serviço de temperatura da CPU' {
      Get-JarvisCpuServiceTemperature
    }
    $cpuTemperatureSource = $null
    if ($null -ne $cpuTemperature) {
      $cpuTemperatureSource = 'Jarvis'
    }
    elseif ($nativeTelemetryAvailable) {
      $cpuTemperature = Read-Metric 'MSI Afterburner' {
        [JarvisNativeTelemetry]::GetAfterburnerCpuTemperature()
      }
      if ($null -ne $cpuTemperature) {
        $cpuTemperatureSource = 'MSI Afterburner'
      }

    }
    $nextGpuSample = $now.AddSeconds($Interval)

  }
  $gpuMemoryUsed = $null
  $gpuMemoryTotal = $null
  $gpuTemperature = $null
  if ($null -ne $gpuTelemetry.MemoryUsedMB) {
    $gpuMemoryUsed = [double]$gpuTelemetry.MemoryUsedMB * 1MB
  }
  if ($null -ne $gpuTelemetry.MemoryTotalMB) {
    $gpuMemoryTotal = [double]$gpuTelemetry.MemoryTotalMB * 1MB
  }
  if ($gpuTelemetry) {
    $gpuTemperature = $gpuTelemetry.TemperatureC
  }
  $fps = $null
  $fpsSource = $null
  $foregroundProcessName = $null
  if ($nativeTelemetryAvailable) {
    $foregroundProcessId = Read-Metric 'Processo em foco' {
      [JarvisNativeTelemetry]::GetForegroundProcessId()
    }
    if ($null -ne $foregroundProcessId -and $foregroundProcessId -gt 0) {
      $fps = Read-Metric 'RTSS' {
        [JarvisNativeTelemetry]::GetForegroundFps([uint32]$foregroundProcessId)
      }
      if ($null -ne $fps) {
        $fpsSource = 'RTSS'
        $foregroundProcessName = Read-Metric 'Nome do processo monitorado' {
          (Get-Process -Id ([int]$foregroundProcessId) -ErrorAction Stop).ProcessName
        }
      }
    }

  }

  # Discos locais: espaço e velocidade de leitura/escrita.
  $io = @{

  }
  foreach ($p in (Read-Metric 'Taxas de disco' {
        Get-CimInstance Win32_PerfFormattedData_PerfDisk_LogicalDisk -OperationTimeoutSec 3 -ErrorAction Stop
  })) {
    $io[$p.Name] = $p
  }
  $disks = @(Read-Metric 'Discos' {
      Get-CimInstance Win32_LogicalDisk -Filter 'DriveType=3' -OperationTimeoutSec 3 -ErrorAction Stop
    } | ForEach-Object {
      @{
        n = $_.DeviceID; t = [double]$_.Size; f = [double]$_.FreeSpace
        r = [double]$io[$_.DeviceID].DiskReadBytesPersec
        w = [double]$io[$_.DeviceID].DiskWriteBytesPersec

      }

  })

  # Rede: as taxas vêm da diferença entre os contadores das interfaces físicas ativas.
  $st = Read-Metric 'Rede' {
    Get-NetAdapter -Physical -ErrorAction Stop | Where-Object Status -eq 'Up' | Get-NetAdapterStatistics -ErrorAction Stop
  }
  $rx = [double]($st | Measure-Object ReceivedBytes -Sum).Sum
  $tx = [double]($st | Measure-Object SentBytes -Sum).Sum
  $down = 0
  $up = 0
  $dt = 0
  if ($prevT) {
    $dt = ($now - $prevT).TotalSeconds
    if ($dt -gt 0) {
      $down = [math]::Max(0, ($rx - $prevRx) / $dt)
      $up = [math]::Max(0, ($tx - $prevTx) / $dt)

    }

  }
  $prevRx = $rx
  $prevTx = $tx
  $prevT = $now

  # O PID serve para comparar amostras. A resposta envia apenas nome e consumo agregados.
  $currentProcessSamples = @{

  }
  $processCpu = @{

  }
  $processRam = @{

  }
  $processElapsed = if ($previousProcessSampleAt) {
    ($now - $previousProcessSampleAt).TotalSeconds
  }
  else {
    0
  }
  foreach ($process in Get-Process -ErrorAction SilentlyContinue) {
    $processName = ([string]$process.ProcessName).Trim()
    if (-not $processName -or $processName -eq 'Idle') {
      continue
    }

    $workingSet = 0L
    try {
      $workingSet = [long]$process.WorkingSet64
    }
    catch {

    }
    if ($workingSet -gt 0) {
      if (-not $processRam.ContainsKey($processName)) {
        $processRam[$processName] = 0L
      }
      $processRam[$processName] += $workingSet

    }

    $cpuSeconds = $null
    try {
      $cpuValue = $process.CPU
      if ($null -ne $cpuValue) {
        $cpuSeconds = [double]$cpuValue
      }

    }
    catch {

    }
    if ($null -eq $cpuSeconds) {
      continue
    }

    $processId = [int]$process.Id
    $currentProcessSamples[$processId] = $cpuSeconds
    if ($processElapsed -le 0 -or -not $previousProcessSamples.ContainsKey($processId)) {
      continue
    }
    $deltaCpu = $cpuSeconds - [double]$previousProcessSamples[$processId]
    if ($deltaCpu -lt 0) {
      continue
    } # O PID pode ter sido reutilizado ou o contador reiniciado.

    $percent = ($deltaCpu / $processElapsed) * 100 / [math]::Max(1, $cores)
    if (-not $processCpu.ContainsKey($processName)) {
      $processCpu[$processName] = 0.0
    }
    $processCpu[$processName] += $percent

  }
  $allProcessNames = @($processCpu.Keys + $processRam.Keys | Sort-Object -Unique)
  $maxProcessCpu = [double](($processCpu.Values | Measure-Object -Maximum).Maximum)
  $maxProcessRam = [double](($processRam.Values | Measure-Object -Maximum).Maximum)
  if ($maxProcessCpu -le 0) {
    $maxProcessCpu = 1
  }
  if ($maxProcessRam -le 0) {
    $maxProcessRam = 1
  }
  # CPU e RAM compartilham a seleção de até quatro nomes, ranqueados pelo consumo relativo.
  $topNames = @($allProcessNames | Sort-Object -Descending -Property {
      $cpuShare = if ($processCpu.ContainsKey($_)) {
        [double]$processCpu[$_] / $maxProcessCpu
      }
      else {
        0
      }
      $ramShare = if ($processRam.ContainsKey($_)) {
        [double]$processRam[$_] / $maxProcessRam
      }
      else {
        0
      }
      $cpuShare + $ramShare

    } | Select-Object -First $processTopLimit)
  $topCpu = @($topNames | Where-Object {
      $processCpu.ContainsKey($_)
    } |
      Sort-Object -Descending -Property {
      [double]$processCpu[$_]
    } |
      ForEach-Object {
      @{
        n = $_; v = [math]::Round([math]::Min(100, [double]$processCpu[$_]), 1)
      }
  })
  $topRam = @($topNames | Where-Object {
      $processRam.ContainsKey($_)
    } |
      Sort-Object -Descending -Property {
      [double]$processRam[$_]
    } |
      ForEach-Object {
      @{
        n = $_; v = [long]$processRam[$_]
      }
  })
  $previousProcessSamples = $currentProcessSamples
  $previousProcessSampleAt = $now

  $data = @{
    ts = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
    os = $osName
    cpuName = $cpuName
    cpuTemperature = $cpuTemperature
    cpuTemperatureSource = $cpuTemperatureSource
    gpuName = $gpuName
    cores = $cores
    cpu = $cpu
    gpu = $gpu
    gpuMemoryUsed = $gpuMemoryUsed
    gpuMemoryTotal = $gpuMemoryTotal
    gpuTemperature = $gpuTemperature
    fps = $fps
    fpsSource = $fpsSource
    foregroundProcessName = $foregroundProcessName
    displays = $estadoColeta.Monitores
    ramTot = $ramTot
    ramUsed = $ramUsed
    ramInstalled = $ramInstalled
    ramType = $ramType
    disks = $disks
    down = $down
    up = $up
    topCpu = $topCpu
    topRam = $topRam

  }

  $json = $data | ConvertTo-Json -Compress -Depth 6

  # O modo -Once também coleta duas amostras para calcular as taxas de rede.
  if ($Once) {
    if (++$runs -ge 2) {
      $json
      break
    }
    Start-Sleep -Seconds $Interval
    continue

  }

  if (-not $httpState.Body) {
    Write-Log "Primeira amostra do helper disponível na porta $Port."
  }
  $httpState.Body = $json
  $httpState.LastSampleUtc = [DateTime]::UtcNow
  $remaining = [int]($now.AddSeconds($Interval) - (Get-Date)).TotalMilliseconds
  if ($remaining -gt 0) { Start-Sleep -Milliseconds $remaining }
}
