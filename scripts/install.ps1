<#
.SYNOPSIS
Instala o My Jarvis Wallpaper ou atualiza o helper existente.
.DESCRIPTION
Detecta Steam, prepara arquivos e pareamento e configura a inicialização.
As etapas opcionais de RTSS e CPU solicitam confirmação ao usuário.
#>
[CmdletBinding()]
param(
  [ValidateRange(0, 15)]
  [Nullable[int]]$ActivateMonitor,
  [switch]$GuideTelemetry,
  [switch]$InstallCpuTemperature,
  [switch]$SkipCpuTemperature,
  [switch]$ConfigureInstalled,
  [string]$RtssInstallerPath,
  [string]$ProgressFile
)

$ErrorActionPreference = 'Stop'
# Preserve acentos nos registros redirecionados pelo assistente Windows.
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
$projectName = 'My-Jarvis-Wallpaper'
$runtimeName = 'MyJarvisWallpaper\Helper'
$startupShortcutName = 'My Jarvis Wallpaper helper.lnk'
$repoRoot = Split-Path -Parent $PSScriptRoot
$wallpaperFiles = @(
  'project.json', 'index.html', 'preview.jpg',
  'assets/css/tokens.css', 'assets/css/base.css',
  'assets/css/componentes.css',
  'assets/css/relogio.css',
  'assets/css/nucleo.css',
  'assets/css/cards/desempenho.css',
  'assets/css/cards/clima.css',
  'assets/css/cards/midia.css',
  'assets/css/cards/discos.css',
  'assets/css/cards/rede.css',
  'assets/css/cards/processos.css',
  'assets/css/cards/sistema.css',
  'assets/css/layouts.css',
  'assets/js/apresentacao.js', 'assets/js/metricas.js',
  'assets/js/integracoes.js', 'assets/js/inicializacao.js'
)
$helperFiles = @(
  'aplicacao/ColetarMetricas.ps1',
  'infraestrutura/TelemetriaNativa.cs',
  'infraestrutura/HttpLocal.ps1',
  'infraestrutura/ProvedoresMetricas.ps1',
  'start-helper.vbs'
)
$createdProject = $null
$createdRuntime = $false
$createdShortcut = $false

# Canal local de progresso para o assistente. A chave nunca é escrita no diagnóstico.
$telemetryWarning = $false
function Report-InstallProgress([int]$Percent, [string]$Message, [string]$Status = 'running') {
  if (-not $ProgressFile) { return }
  $safeMessage = $Message -replace '(?i)[a-f0-9]{64}', '[valor protegido]'
  $event = @{ percent = $Percent; message = $safeMessage; status = $Status } | ConvertTo-Json -Compress
  [IO.File]::AppendAllText($ProgressFile, $event + [Environment]::NewLine, [Text.UTF8Encoding]::new($false))
}
function Confirm-Setup([string]$Message) {
  Add-Type -AssemblyName System.Windows.Forms
  return [Windows.Forms.MessageBox]::Show($Message, 'My Jarvis Wallpaper', 'YesNo', 'Question') -eq [Windows.Forms.DialogResult]::Yes
}

# ── Descoberta de dependências locais ────────────────────────────────────────
function Get-SteamRoots {
  $roots = New-Object 'System.Collections.Generic.List[string]'
  $registryPaths = @(
    'HKCU:\Software\Valve\Steam',
    'HKLM:\Software\WOW6432Node\Valve\Steam',
    'HKLM:\Software\Valve\Steam'
  )
  foreach ($registryPath in $registryPaths) {
    try {
      $steamPath = (Get-ItemProperty -LiteralPath $registryPath -ErrorAction Stop).SteamPath
      if ($steamPath) {
        $roots.Add(($steamPath -replace '/', '\'))
      }

    }
    catch {

    }

  }
  $roots.Add('C:\Program Files (x86)\Steam')
  $roots.Add('C:\Program Files\Steam')

  foreach ($root in @($roots.ToArray())) {
    $vdf = Join-Path $root 'steamapps\libraryfolders.vdf'
    if (-not (Test-Path -LiteralPath $vdf -PathType Leaf)) {
      continue
    }
    try {
      $text = [IO.File]::ReadAllText($vdf)
      foreach ($match in [regex]::Matches($text, '"path"\s+"((?:\\.|[^"])*)"')) {
        $library = $match.Groups[1].Value -replace '\\\\', '\'
        if ($library) {
          $roots.Add($library)
        }

      }

    }
    catch {

    }

  }
  return @($roots.ToArray() | ForEach-Object {
      [IO.Path]::GetFullPath($_)
    } | Select-Object -Unique)
}

function Find-BundledWallpaper {
  $candidate = Join-Path $repoRoot 'wallpaper'
  foreach ($requiredFile in $wallpaperFiles) {
    if (-not (Test-Path -LiteralPath (Join-Path $candidate $requiredFile) -PathType Leaf)) {
      throw "Arquivo do wallpaper ausente no pacote: $requiredFile"

    }

  }
  try {
    $null = [IO.File]::ReadAllText((Join-Path $candidate 'project.json')) | ConvertFrom-Json -ErrorAction Stop
  }
  catch {
    throw 'O project.json incluído no pacote não é JSON válido.'
  }
  return $candidate
}

function Find-WallpaperEngine {
  foreach ($steamRoot in Get-SteamRoots) {
    $candidate = Join-Path $steamRoot 'steamapps\common\wallpaper_engine\wallpaper64.exe'
    if (Test-Path -LiteralPath $candidate -PathType Leaf) {
      return [pscustomobject]@{
        Executable = $candidate
        Projects = Join-Path (Split-Path -Parent $candidate) 'projects\myprojects'

      }

    }

  }
  throw 'Não encontrei o Wallpaper Engine instalado nas bibliotecas Steam detectadas.'
}

function New-PairingKey {
  $bytes = New-Object byte[] 32
  $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
  try {
    $rng.GetBytes($bytes)
  }
  finally {
    $rng.Dispose()
  }
  return [BitConverter]::ToString($bytes).Replace('-', '').ToLowerInvariant()
}

function Set-FileText([string]$Path, [string]$Content) {
  [IO.File]::WriteAllText($Path, $Content, (New-Object Text.UTF8Encoding($false)))
}

function Find-RtssExecutable {
  foreach ($registryPath in 'HKLM:\SOFTWARE\WOW6432Node\Unwinder\RTSS', 'HKLM:\SOFTWARE\Unwinder\RTSS') {
    $directory = (Get-ItemProperty -LiteralPath $registryPath -ErrorAction SilentlyContinue).InstallDir
    if (-not $directory -or -not [IO.Path]::IsPathRooted($directory)) {
      continue
    }
    $candidate = Join-Path $directory 'RTSS.exe'
    if (Test-Path -LiteralPath $candidate -PathType Leaf) {
      return $candidate
    }

  }
  foreach ($directory in @(${env:ProgramFiles(x86)}, $env:ProgramFiles, $env:ProgramW6432)) {
    if (-not $directory) {
      continue
    }
    $candidate = Join-Path $directory 'RivaTuner Statistics Server\RTSS.exe'
    if (Test-Path -LiteralPath $candidate -PathType Leaf) {
      return $candidate
    }

  }
}

# ── Instalação guiada do RTSS e validação do editor ───────────────────────────
function Assert-RtssPublisher([string]$Path) {
  # O assistente pode ser iniciado pelo PowerShell 7. Carregue o módulo do
  # Windows PowerShell atual, evitando resolver uma versão herdada do processo pai.
  Import-Module (Join-Path $PSHOME 'Modules\Microsoft.PowerShell.Security\Microsoft.PowerShell.Security.psd1') -ErrorAction Stop
  $signature = Get-AuthenticodeSignature -LiteralPath $Path
  $publisher = if ($signature.SignerCertificate) {
    $signature.SignerCertificate.GetNameInfo([Security.Cryptography.X509Certificates.X509NameType]::SimpleName, $false)

  }
  if ($signature.Status -ne 'Valid' -or $publisher -ine 'MICRO-STAR INTERNATIONAL CO., LTD.') {
    throw 'O Windows não confirmou a assinatura esperada da MSI. Use o arquivo da página oficial do RTSS.'

  }
}

function Invoke-RtssSetup([IO.FileInfo]$Download) {
  $setupNamePattern = '^RTSSSetup[0-9]*\.exe$'
  $temporarySetup = $null
  try {
    if ($Download.Extension -ieq '.zip') {
      Add-Type -AssemblyName System.IO.Compression.FileSystem
      $archive = [IO.Compression.ZipFile]::OpenRead($Download.FullName)
      try {
        $entries = @($archive.Entries | Where-Object {
            $_.FullName -match $setupNamePattern
        })
        if ($entries.Count -ne 1) {
          throw 'O ZIP deve conter um único RTSSSetup na raiz.'
        }
        # Extraia somente o instalador esperado para um nome local, sem usar caminhos do ZIP.
        $temporarySetup = Join-Path ([IO.Path]::GetTempPath()) ('JarvisRtss-' + [guid]::NewGuid().ToString('N') + '.exe')
        [IO.Compression.ZipFileExtensions]::ExtractToFile($entries[0], $temporarySetup)

      }
      finally {
        $archive.Dispose()
      }
      $selectedSetup = $temporarySetup

    }
    elseif ($Download.Name -match $setupNamePattern) {
      $selectedSetup = $Download.FullName

    }
    else {
      throw 'Selecione o ZIP oficial ou o executável RTSSSetup extraído dele.'

    }
    Assert-RtssPublisher $selectedSetup
    Report-InstallProgress 79 'Instalador do RTSS verificado. Confirme a autorização do Windows.'
    # /S é o modo silencioso do instalador oficial NSIS; a autorização UAC
    # continua sendo solicitada pelo Windows. O assistente do Jarvis mostra a etapa.
    $process = Start-Process -FilePath $selectedSetup -ArgumentList '/S' -Verb RunAs -Wait -PassThru
    if ($process.ExitCode -notin 0, 3010) {
      throw "O instalador do RTSS retornou o código $($process.ExitCode)."
    }
    if ($process.ExitCode -eq 3010) {
      $script:telemetryWarning = $true
      Report-InstallProgress 80 'RTSS instalado; o Windows precisa ser reiniciado.' 'warning'
      Write-Warning 'O instalador do RTSS solicitou a reinicialização do Windows.'
    }

  }
  finally {
    if ($temporarySetup) {
      [IO.File]::Delete($temporarySetup)
    }

  }
}

function Save-OfficialRtssArchive([string]$Destination) {
  # Versão e SHA-256 fixados pelo manifesto Guru3D.RTSS 7.3.7 do WinGet.
  $uri = 'https://ftp.nluug.nl/pub/games/PC/guru3d/afterburner/%5BGuru3D%5D-RTSSSetup737Build28314.zip'
  $sha256 = '9B084A8CB3E53EC1A673894D0B66E22B16C9FD8785636B020B2D422F3F2A820E'
  Invoke-WebRequest -Uri $uri -OutFile $Destination -TimeoutSec 60 -UseBasicParsing
  if ((Get-FileHash -LiteralPath $Destination -Algorithm SHA256).Hash -cne $sha256) {
    throw 'O SHA-256 do arquivo baixado não corresponde ao pacote esperado.'
  }
}

function Select-RtssInstaller {
  if (-not (Confirm-Setup 'O download automático do RTSS falhou. Abrir a página oficial para baixar e selecionar o arquivo?')) { return }
  Start-Process 'https://www.guru3d.com/download/rtss-rivatuner-statistics-server-download/'
  Add-Type -AssemblyName System.Windows.Forms
  $dialog = [Windows.Forms.OpenFileDialog]::new()
  $dialog.Title = 'Selecione o RTSS baixado do Guru3D'
  $dialog.Filter = 'RTSS (*.zip;RTSSSetup*.exe)|*.zip;RTSSSetup*.exe'
  $dialog.CheckFileExists = $true
  try {
    if ($dialog.ShowDialog() -eq [Windows.Forms.DialogResult]::OK) {
      Get-Item -LiteralPath $dialog.FileName
    }
  } finally { $dialog.Dispose() }
}

function Install-RequestedRtss {
  if ($RtssInstallerPath) {
    Invoke-RtssSetup (Get-Item -LiteralPath $RtssInstallerPath -ErrorAction Stop)
    return
  }
  $archive = Join-Path ([IO.Path]::GetTempPath()) ('JarvisRtss-' + [guid]::NewGuid().ToString('N') + '.zip')
  try {
    Report-InstallProgress 76 'Baixando o RTSS automaticamente.'
    try {
      Save-OfficialRtssArchive $archive
      $download = Get-Item -LiteralPath $archive
    } catch {
      Report-InstallProgress 77 ("Download automático do RTSS indisponível: " + $_.Exception.Message) 'warning'
      $download = Select-RtssInstaller
      if (-not $download) {
        $script:telemetryWarning = $true
        Report-InstallProgress 80 'Instalação do RTSS ficou pendente.' 'warning'
        return
      }
    }
    Invoke-RtssSetup $download
  } finally {
    [IO.File]::Delete($archive)
  }
}

function Show-TelemetrySetup {
  if (Get-Process -Name 'RTSS' -ErrorAction SilentlyContinue) {
    Write-Host 'FPS: RTSS em execução. A leitura fica disponível quando ele detectar o aplicativo em foco.'
    return

  }
  $rtss = Find-RtssExecutable
  if (-not $rtss) {
    Install-RequestedRtss
    $rtss = Find-RtssExecutable
  }
  if (-not $rtss) {
    $script:telemetryWarning = $true
    Report-InstallProgress 80 'RTSS ainda não detectado. A leitura de FPS ficará indisponível.' 'warning'
    return

  }
  if (-not (Get-Process -Name 'RTSS' -ErrorAction SilentlyContinue)) {
    Assert-RtssPublisher $rtss
    Start-Process -FilePath $rtss -WorkingDirectory (Split-Path -Parent $rtss) -WindowStyle Hidden

  }
  if (-not (Get-Process -Name 'RTSS' -ErrorAction SilentlyContinue)) {
    $script:telemetryWarning = $true
    Report-InstallProgress 80 'RTSS instalado, mas precisa estar aberto para medir FPS.' 'warning'
  }
  Write-Host 'Para medir FPS, mantenha o RTSS em execução com a detecção do aplicativo ativada.'
}

# ── Instalação elevada do serviço de CPU ─────────────────────────────────────
function Install-CpuTemperatureService {
  if (Get-Service -Name 'MyJarvisWallpaperCpuTemperature' -ErrorAction SilentlyContinue) {
    Write-Host 'O serviço de temperatura do Jarvis já está instalado.'
    return

  }
  $setup = Join-Path $PSScriptRoot 'Install-CpuTemperature.ps1'
  $readerSid = [Security.Principal.WindowsIdentity]::GetCurrent().User.Value
  $windowsPowerShell = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
  $arguments = '-NoProfile -ExecutionPolicy Bypass -File "' + $setup + '" -ReaderSid ' + $readerSid
  $child = Start-Process -FilePath $windowsPowerShell -ArgumentList $arguments -WindowStyle Hidden -Verb RunAs -Wait -PassThru
  switch ($child.ExitCode) {
    0 {
      Write-Host 'Serviço de temperatura instalado. O cartão só aparece se o sensor fornecer dados.'
    }
    3010 {
      $script:telemetryWarning = $true
      Report-InstallProgress 95 'Coletor de CPU instalado; reinicie o Windows para carregar o driver.' 'warning'
      Write-Host 'Serviço de temperatura instalado. Reinicie o Windows para carregar o driver.'
    }
    default {
      throw "A instalação de temperatura da CPU retornou o código $($child.ExitCode)."
    }

  }
}

# O wallpaper recebe a mesma chave que o helper. Ela é criada durante a instalação.
function Initialize-WallpaperPairing([string]$Stage, [string]$Key, [string]$Version) {
  Set-FileText (Join-Path $Stage 'helper-key.js') "Object.defineProperty(window, 'myJarvisWallpaperPairingKey', { value: '$Key', configurable: true, writable: false });"
  Set-FileText (Join-Path $Stage '.jarvis-local-install.json') (@{
      product = 'My Jarvis Wallpaper'
      version = $Version
      source = 'repository bundle'
      createdUtc = [DateTime]::UtcNow.ToString('o')

    } | ConvertTo-Json)
}

try {
  Report-InstallProgress 5 'Conferindo arquivos e versão do projeto.'
  $packagePath = Join-Path $repoRoot 'package.json'
  if (-not (Test-Path -LiteralPath $packagePath -PathType Leaf)) {
    throw 'O arquivo package.json está ausente no pacote.'

  }
  $package = Get-Content -LiteralPath $packagePath -Raw -Encoding UTF8 | ConvertFrom-Json
  if ($package.version -isnot [string] -or $package.version -cnotmatch '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$') {
    throw 'Informe a versão em package.json no formato MAJOR.MINOR.PATCH, por exemplo 0.1.0.'

  }
  $installedVersion = $package.version
  $helperDirectory = Join-Path $repoRoot 'helper'
  foreach ($file in $helperFiles) {
    if (-not (Test-Path -LiteralPath (Join-Path $helperDirectory $file) -PathType Leaf)) {
      throw "Arquivo do helper ausente no pacote: $file"

    }

  }
  $source = Find-BundledWallpaper
  Report-InstallProgress 15 'Localizando o Wallpaper Engine.'
  $engine = Find-WallpaperEngine
  $destination = Join-Path $engine.Projects $projectName
  $runtime = Join-Path $env:LOCALAPPDATA $runtimeName
  $startup = [Environment]::GetFolderPath('Startup')
  $shortcutPath = Join-Path $startup $startupShortcutName

  if ($ConfigureInstalled) {
    Report-InstallProgress 25 'Verificando a instalação existente.'
    $state = Get-Content -LiteralPath (Join-Path $runtime 'install-state.json') -Raw | ConvertFrom-Json
    $visual = Get-Content -LiteralPath (Join-Path $destination '.jarvis-local-install.json') -Raw | ConvertFrom-Json
    if ($state.product -ne 'My Jarvis Wallpaper helper' -or $visual.product -ne 'My Jarvis Wallpaper' -or $state.localProject -ine $destination) {
      throw 'A instalação não corresponde ao produto e caminho esperados.'
    }
    $key = [IO.File]::ReadAllText((Join-Path $runtime 'pairing.key')).Trim()
    if ($key -cnotmatch '^[a-f0-9]{64}$') { throw 'Pareamento local inválido.' }
    $null = Invoke-RestMethod -Uri 'http://127.0.0.1:47811/stats' -Headers @{ 'X-Wallpaper-Key' = $key; Origin = 'null' } -TimeoutSec 5
    Report-InstallProgress 65 'Helper ativo e pareamento confirmado.'
  } else {
  if ((Test-Path -LiteralPath $destination)) {
    throw "O destino já existe: $destination`nNão vou sobrescrever configurações ou arquivos locais. Execute uninstall.vbs antes de instalar novamente."

  }
  if ((Test-Path -LiteralPath $runtime)) {
    throw "A pasta do helper já existe: $runtime`nExecute uninstall.vbs antes de instalar novamente."

  }
  if ((Test-Path -LiteralPath $shortcutPath)) {
    throw "Já existe um atalho do Jarvis na pasta de inicialização. Execute uninstall.vbs antes de instalar novamente."

  }

  Report-InstallProgress 25 'Preparando a entrada visual do wallpaper.'
  New-Item -ItemType Directory -Path $engine.Projects -Force | Out-Null
  # Prepara todos os arquivos antes de mover a pasta para o nome definitivo.
  $stage = Join-Path $engine.Projects ('.jarvis-stage-' + [guid]::NewGuid().ToString('N'))
  New-Item -ItemType Directory -Path $stage | Out-Null
  try {
    foreach ($file in $wallpaperFiles) {
      $target = Join-Path $stage $file
      [void][IO.Directory]::CreateDirectory((Split-Path -Parent $target))
      Copy-Item -LiteralPath (Join-Path $source $file) -Destination $target

    }
    $key = New-PairingKey
    Initialize-WallpaperPairing -Stage $stage -Key $key -Version $installedVersion
    Move-Item -LiteralPath $stage -Destination $destination
    $createdProject = $destination

  }
  catch {
    if (Test-Path -LiteralPath $stage) {
      Remove-Item -LiteralPath $stage -Recurse -Force
    }
    throw

  }

  Report-InstallProgress 45 'Instalando o helper e a inicialização automática.'
  New-Item -ItemType Directory -Path $runtime | Out-Null
  $createdRuntime = $true
  foreach ($file in $helperFiles) {
    $target = Join-Path $runtime $file
    [void][IO.Directory]::CreateDirectory((Split-Path -Parent $target))
    Copy-Item -LiteralPath (Join-Path $helperDirectory $file) -Destination $target

  }
  Set-FileText (Join-Path $runtime 'pairing.key') $key
  Set-FileText (Join-Path $runtime 'install-state.json') (@{
      product = 'My Jarvis Wallpaper helper'
      version = $installedVersion
      wallpaperSource = 'repository bundle'
      localProject = $destination
      createdUtc = [DateTime]::UtcNow.ToString('o')

    } | ConvertTo-Json)

  $shell = New-Object -ComObject WScript.Shell
  $shortcut = $shell.CreateShortcut($shortcutPath)
  $shortcut.TargetPath = Join-Path $env:WINDIR 'System32\wscript.exe'
  $shortcut.Arguments = '"' + (Join-Path $runtime 'start-helper.vbs') + '"'
  $shortcut.WorkingDirectory = $runtime
  $shortcut.Description = 'Inicia o helper local do Jarvis para Wallpaper Engine'
  $shortcut.Save()
  $createdShortcut = $true
  Start-Process -FilePath $shortcut.TargetPath -ArgumentList $shortcut.Arguments -WindowStyle Hidden
  Report-InstallProgress 55 'Iniciando o helper e validando a conexão local.'
  # Só conclui a instalação após confirmar que o endpoint aceita a chave recém-criada.
  $headers = @{
    'X-Wallpaper-Key' = $key
    Origin = 'null'
  }
  $response = $null
  $lastProbeError = $null
  $deadline = [DateTime]::UtcNow.AddSeconds(50)
  while ([DateTime]::UtcNow -lt $deadline) {
    try {
      $response = Invoke-WebRequest -Uri 'http://127.0.0.1:47811/stats' -Headers $headers -UseBasicParsing -TimeoutSec 3
      if ($response.StatusCode -eq 200) {
        break
      }
      throw "status HTTP $($response.StatusCode)"

    }
    catch {
      $lastProbeError = $_.Exception.Message
      Start-Sleep -Seconds 2

    }

  }
  if (-not $response -or $response.StatusCode -ne 200) {
    throw "O helper não concluiu o pareamento no prazo. Último erro: $lastProbeError"

  }

  Write-Host 'Helper instalado e pareado; coleta periódica ativa.' -ForegroundColor Green
  Write-Host "Projeto local do Wallpaper Engine: $destination"
  Write-Host 'Os arquivos do repositório não foram alterados.'
  Write-Host 'A chave foi gerada neste computador; não a compartilhe nem copie para outra máquina.'

  if ($null -ne $ActivateMonitor) {
    $engineProcess = Get-Process -Name 'wallpaper64', 'wallpaper32' -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $engineProcess) {
      Write-Warning 'Wallpaper Engine não está aberto. O projeto foi preparado; abra o app e selecione a cópia local.'

    }
    else {
      $projectJson = Join-Path $destination 'project.json'
      $arguments = '-control openWallpaper -file "' + $projectJson + '" -monitor ' + [int]$ActivateMonitor
      Start-Process -FilePath $engine.Executable -ArgumentList $arguments
      Write-Host "Cópia local aberta no monitor $ActivateMonitor."

    }

  }
  else {
    Write-Host 'Para aplicar: abra a biblioteca do Wallpaper Engine e escolha “My Jarvis Wallpaper”.'
    Write-Host 'Use -ActivateMonitor N para abrir diretamente num monitor (índice começa em 0).'

  }
  }
}
catch {
  Report-InstallProgress 0 $_.Exception.Message 'error'
  if ($createdShortcut -and (Test-Path -LiteralPath $shortcutPath -PathType Leaf)) {
    Remove-Item -LiteralPath $shortcutPath -Force -ErrorAction SilentlyContinue

  }
  if ($createdRuntime -and (Test-Path -LiteralPath $runtime)) {
    Get-CimInstance Win32_Process -Filter "Name='wscript.exe'" -ErrorAction SilentlyContinue |
      Where-Object {
      $_.CommandLine -and $_.CommandLine.Contains((Join-Path $runtime 'start-helper.vbs'))
    } |
      ForEach-Object {
      Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
    }
    Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" -ErrorAction SilentlyContinue |
      Where-Object {
      $_.CommandLine -and $_.CommandLine.Contains((Join-Path $runtime 'aplicacao\ColetarMetricas.ps1'))
    } |
      ForEach-Object {
      Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue
    }

  }
  if ($createdRuntime -and (Test-Path -LiteralPath $runtime)) {
    Remove-Item -LiteralPath $runtime -Recurse -Force

  }
  if ($createdProject -and (Test-Path -LiteralPath $createdProject)) {
    Remove-Item -LiteralPath $createdProject -Recurse -Force

  }
  throw
}

if ($GuideTelemetry) {
  Report-InstallProgress 75 'Configurando FPS pelo RTSS. Confira as janelas de confirmação.'
  try {
    Show-TelemetrySetup
  }
  catch {
    $telemetryWarning = $true
    Report-InstallProgress 80 ("FPS pendente: " + $_.Exception.Message) 'warning'
    Write-Warning "A etapa de FPS não foi concluída: $($_.Exception.Message)" 
  }
  if (-not $SkipCpuTemperature -and -not $InstallCpuTemperature -and -not (Get-Service -Name 'MyJarvisWallpaperCpuTemperature' -ErrorAction SilentlyContinue)) {
    $InstallCpuTemperature = Confirm-Setup 'Ativar temperatura da CPU com o driver PawnIO e coletor local? O Windows solicitará autorização.'

  }
}
if ($InstallCpuTemperature) {
  Report-InstallProgress 85 'Instalando o coletor de CPU. Confirme a solicitação do Windows.'
  try {
    Install-CpuTemperatureService
  }
  catch {
    $telemetryWarning = $true
    Report-InstallProgress 90 ("Temperatura da CPU pendente: " + $_.Exception.Message) 'warning'
    Write-Warning "A temperatura da CPU ficou pendente: $($_.Exception.Message)" 
  }
}

$restartWallpaperEngine = 'Feche e reabra o Wallpaper Engine. Selecione My Jarvis Wallpaper em cada monitor para aplicar a instalação.'
Write-Host $restartWallpaperEngine
if ($telemetryWarning) {
  Report-InstallProgress 100 "Instalação principal concluída com integrações pendentes. Confira os avisos. $restartWallpaperEngine" 'warning'
} else {
  Report-InstallProgress 100 "Instalação concluída. $restartWallpaperEngine" 'complete'
}
