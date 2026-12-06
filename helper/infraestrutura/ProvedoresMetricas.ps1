# Adaptadores de leitura. A periodicidade pertence a ColetarMetricas.ps1.
# ── Monitores do Windows ────────────────────────────────────────────────────
function Get-DisplayList([bool]$NativeTelemetryAvailable, [scriptblock]$OnFailure) {
  $result = @()
  if (-not $NativeTelemetryAvailable) {
    return $result
  }
  try {
    $screenNumber = 0
    foreach ($screen in [System.Windows.Forms.Screen]::AllScreens | Sort-Object DeviceName) {
      $mode = [JarvisNativeTelemetry]::GetDisplayMode($screen.DeviceName)
      if (-not $mode -or $mode[0] -le 0 -or $mode[1] -le 0) {
        continue
      }
      $screenNumber++
      $refreshRate = $null
      if ($mode[2] -gt 1) {
        $refreshRate = [int]$mode[2]
      }
      $result += @{
        n = "Tela $screenNumber"
        primary = [bool]$screen.Primary
        width = [int]$mode[0]
        height = [int]$mode[1]
        hz = $refreshRate

      }

    }

  }
  catch {
    if ($OnFailure) { & $OnFailure 'Monitores' $_ }
    return @()
  }
  return $result
}

# ── Amostra de CPU com validação de idade e formato ──────────────────────────
function Get-JarvisCpuServiceTemperature {
  $programFiles = if ($env:ProgramW6432) {
    $env:ProgramW6432
  }
  else {
    $env:ProgramFiles
  }
  if (-not $programFiles) {
    return $null
  }
  $sample = Join-Path $programFiles 'MyJarvisWallpaper\CpuTelemetry\cpu-temperature.txt'
  try {
    $file = Get-Item -LiteralPath $sample -ErrorAction Stop
    if ($file.Length -gt 64) {
      return $null
    }
    $text = [IO.File]::ReadAllText($file.FullName)
    if ($text -cnotmatch '^(?<time>[0-9]{1,12})\|(?<value>[0-9]{1,3}\.[0-9])$') {
      return $null
    }
    $age = [DateTimeOffset]::UtcNow.ToUnixTimeSeconds() - [long]$Matches.time
    $value = [double]::Parse($Matches.value, [Globalization.CultureInfo]::InvariantCulture)
    if ($age -ge 0 -and $age -le 15 -and $value -gt 0 -and $value -le 150) {
      return $value
    }

  }
  catch [System.Management.Automation.ItemNotFoundException] {
    return $null
  }
}

function Convert-NvidiaValue([string]$value) {
  $parsed = 0.0
  if ([double]::TryParse($value, [System.Globalization.NumberStyles]::Float,
      [System.Globalization.CultureInfo]::InvariantCulture, [ref]$parsed)) {
    return $parsed
  }
  return $null
}

function Get-NvidiaTelemetry([string]$expectedName, [string]$Executable, [scriptblock]$OnFailure) {
  if (-not $Executable) {
    return $null
  }
  $process = New-Object System.Diagnostics.Process
  $process.StartInfo.FileName = $Executable
  $process.StartInfo.Arguments = '--query-gpu=name,memory.used,memory.total,temperature.gpu --format=csv,noheader,nounits'
  $process.StartInfo.UseShellExecute = $false
  $process.StartInfo.CreateNoWindow = $true
  $process.StartInfo.RedirectStandardOutput = $true
  $process.StartInfo.RedirectStandardError = $true
  try {
    if (-not $process.Start()) {
      throw 'Falha ao iniciar a leitura NVIDIA.'
    }
    # Drena as duas saídas em paralelo para o utilitário não travar se um buffer encher.
    $output = $process.StandardOutput.ReadToEndAsync()
    $errorOutput = $process.StandardError.ReadToEndAsync()
    if (-not $process.WaitForExit(1500)) {
      if (-not $process.HasExited) {
        $process.Kill()
      }
      throw [TimeoutException]::new('Tempo limite da leitura NVIDIA.')

    }
    if ($process.ExitCode -ne 0) {
      throw 'Falha na leitura NVIDIA.'
    }
    if (-not ($output.Wait(200) -and $errorOutput.Wait(200))) {
      throw [TimeoutException]::new('Leitura NVIDIA incompleta.')
    }
    $rows = $output.Result -split '\r?\n'
    $samples = foreach ($row in $rows) {
      $columns = ([string]$row) -split '\s*,\s*', 4
      if ($columns.Count -lt 4) {
        continue
      }
      [pscustomobject]@{
        Name = $columns[0].Trim()
        MemoryUsedMB = Convert-NvidiaValue $columns[1].Trim()
        MemoryTotalMB = Convert-NvidiaValue $columns[2].Trim()
        TemperatureC = Convert-NvidiaValue $columns[3].Trim()

      }

    }
    if (-not $samples) {
      return $null
    }
    $selected = $samples | Where-Object {
      $_.Name -eq $expectedName
    } | Select-Object -First 1
    return $selected

  }
  catch {
    if ($OnFailure) { & $OnFailure 'NVIDIA' $_ }
    return $null
  }
  finally {
    $process.Dispose()
  }
}
