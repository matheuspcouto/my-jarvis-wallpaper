<#
.SYNOPSIS
Remove os componentes locais do My Jarvis Wallpaper por um fluxo guiado.
#>
[CmdletBinding()]
param([string]$UserSid, [string]$ProgressFile, [switch]$RemoveRtss, [switch]$RemovePawnIo, [switch]$FromAssistant)

$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
Add-Type -AssemblyName System.Windows.Forms
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = [Security.Principal.WindowsPrincipal]::new($identity)

function Confirm-Removal([string]$Message) {
  return [Windows.Forms.MessageBox]::Show(
    $Message, 'My Jarvis Wallpaper',
    [Windows.Forms.MessageBoxButtons]::YesNo,
    [Windows.Forms.MessageBoxIcon]::Question
  ) -eq [Windows.Forms.DialogResult]::Yes
}

function Report-Removal([int]$Percent, [string]$Message, [string]$Status = 'running') {
  if (-not $ProgressFile) { return }
  $event = @{ percent = $Percent; message = $Message; status = $Status } | ConvertTo-Json -Compress
  [IO.File]::AppendAllText($ProgressFile, $event + [Environment]::NewLine, [Text.UTF8Encoding]::new($false))
}

function Get-JarvisMonitorLocation([string]$Config, [string]$Project) {
  $profile = (Get-Content -LiteralPath $Config -Raw -Encoding UTF8 | ConvertFrom-Json).PSObject.Properties[$env:USERNAME]
  if (-not $profile) { return }
  $selected = $profile.Value.general.wallpaperconfig.selectedwallpapers
  if (-not $selected) { return }
  foreach ($entry in $selected.PSObject.Properties) {
    $file = [string]$entry.Value.file
    if ($file.Replace('/', '\') -in (Join-Path $Project 'index.html'), (Join-Path $Project 'project.json') -and
      $entry.Name -cmatch '^Monitor[0-9]+$') { $entry.Name }
  }
}

function Get-JarvisWallpaperEngineExecutable($Running) {
  $executables = @($Running | ForEach-Object Path | Where-Object { $_ })
  $state = Join-Path $env:LOCALAPPDATA 'MyJarvisWallpaper\Helper\install-state.json'
  if (Test-Path -LiteralPath $state -PathType Leaf) {
    $path = (Get-Content -LiteralPath $state -Raw -Encoding UTF8 | ConvertFrom-Json).localProject
    if ($path -and $path.EndsWith('\projects\myprojects\My-Jarvis-Wallpaper', [StringComparison]::OrdinalIgnoreCase)) {
      $engineRoot = Split-Path (Split-Path (Split-Path $path))
      $executables += Join-Path $engineRoot 'wallpaper64.exe'
    }
  }
  $steam = (Get-ItemProperty -LiteralPath 'HKCU:\Software\Valve\Steam' -ErrorAction SilentlyContinue).SteamPath
  foreach ($root in @($steam, (Join-Path ${env:ProgramFiles(x86)} 'Steam')) | Where-Object { $_ }) {
    $executables += Join-Path $root 'steamapps\common\wallpaper_engine\wallpaper64.exe'
  }
  $executables | ForEach-Object { [IO.Path]::GetFullPath($_) } | Sort-Object -Unique
}

function Disconnect-JarvisWallpaper {
  $running = @(Get-Process wallpaper64,wallpaper32 -ErrorAction SilentlyContinue)
  foreach ($exe in @(Get-JarvisWallpaperEngineExecutable $running)) {
    $engineRoot = Split-Path -Parent $exe
    $config = Join-Path $engineRoot 'config.json'
    if (-not (Test-Path -LiteralPath $config -PathType Leaf)) { continue }
    $project = Join-Path $engineRoot 'projects\myprojects\My-Jarvis-Wallpaper'
    $locations = @(Get-JarvisMonitorLocation $config $project)
    if (-not $locations) { continue }
    $activeExe = $running | Where-Object { $_.Path -and (Split-Path -Parent $_.Path) -ieq $engineRoot } | Select-Object -First 1
    if (-not $activeExe) { throw 'Abra o Wallpaper Engine e execute o desinstalador novamente para desvincular o My Jarvis Wallpaper.' }
    foreach ($location in $locations) {
      # O identificador do perfil continua válido mesmo quando o índice físico muda.
      $process = Start-Process -FilePath $activeExe.Path -ArgumentList "-control closeWallpaper -location $location" -WindowStyle Hidden -Wait -PassThru
      if ($process.ExitCode -ne 0) { throw "O Wallpaper Engine não desvinculou $location." }
    }
    for ($attempt = 0; $attempt -lt 10; $attempt++) {
      if (-not @(Get-JarvisMonitorLocation $config $project)) { break }
      Start-Sleep -Milliseconds 500
    }
    if (@(Get-JarvisMonitorLocation $config $project)) { throw 'O Wallpaper Engine não confirmou o desvínculo. Feche a seleção do Jarvis no Wallpaper Engine e tente novamente.' }
  }
}

function Format-DependencyResult([bool]$Selected, [bool]$Pending) {
  if (-not $Selected) { return 'manter (remoção não selecionada)' }
  if ($Pending) { return 'remoção pendente' }
  return 'removido ou já ausente'
}

function Report-RemovalResult([int]$Code, [bool]$Rtss, [bool]$PawnIo) {
  $message = 'Jarvis: removido. RTSS: ' + (Format-DependencyResult $Rtss ([bool]($Code -band 2)))
  $message += '. PawnIO: ' + (Format-DependencyResult $PawnIo ([bool]($Code -band 4))) + '.'
  if ($Code -band 8) { $message += ' As etapas de remoção foram executadas. Reinicie o Windows agora e abra o desinstalador novamente para conferir.' }
  elseif ($Code) { $message += ' Execute novamente apenas para as dependências pendentes.' }
  $status = if ($Code) { 'warning' } else { 'complete' }
  Report-Removal 100 $message $status
  if (-not $ProgressFile -and -not $FromAssistant) { [void][Windows.Forms.MessageBox]::Show($message, 'My Jarvis Wallpaper') }
}

$FromAssistant = $FromAssistant -or [bool]$ProgressFile
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
  if (-not $FromAssistant -and -not (Confirm-Removal 'Remover o wallpaper, o helper e o serviço de CPU?')) { return }
  $arguments = '-NoProfile -ExecutionPolicy Bypass -File "' + $PSCommandPath + '" -UserSid ' + $identity.User.Value
  if ($FromAssistant) { $arguments += ' -FromAssistant' }
  if ($RemoveRtss) { $arguments += ' -RemoveRtss' }
  if ($RemovePawnIo) { $arguments += ' -RemovePawnIo' }
  try {
    Report-Removal 10 'Desvinculando o My Jarvis Wallpaper dos monitores.'
    Disconnect-JarvisWallpaper
    Report-Removal 30 'Confirme a autorização do Windows. Se uma etapa oferecer reiniciar, escolha reiniciar mais tarde e aguarde o resultado final.'
    $child = Start-Process -FilePath "$env:WINDIR\System32\WindowsPowerShell\v1.0\powershell.exe" -ArgumentList $arguments -WindowStyle Hidden -Verb RunAs -Wait -PassThru
    if ($child.ExitCode -notin 0,2,4,6,8,10,12,14) { throw 'A remoção não foi concluída. Confira o aviso do desinstalador.' }
    Report-RemovalResult $child.ExitCode $RemoveRtss $RemovePawnIo
  } catch {
    Report-Removal 0 $_.Exception.Message 'error'
    throw
  }
  return
}
if ($UserSid -and $UserSid -ne $identity.User.Value) {
  throw 'Execute a desinstalação com a mesma conta que instalou o Jarvis.'
}
if (-not $UserSid -and -not $FromAssistant -and -not (Confirm-Removal 'Remover o My Jarvis Wallpaper deste usuário e seu serviço de CPU?')) { return }

# Toda remoção recursiva verifica caminho absoluto, marcador e ausência de links.
function Assert-PlainDirectory([string]$Path) {
  $item = Get-Item -LiteralPath $Path -Force
  if (-not $item.PSIsContainer -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
    throw "Diretório inválido para remoção: $Path"
  }
  $links = @(Get-ChildItem -LiteralPath $Path -Recurse -Force -Attributes ReparsePoint)
  if ($links.Count) { throw "O diretório contém links e precisa de inspeção: $Path" }
}

function Remove-OptionalTool([string]$DisplayNamePattern, [string]$Label) {
  $entries = foreach ($path in 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*') {
    Get-ItemProperty -Path $path -ErrorAction SilentlyContinue |
      Where-Object { $_.DisplayName -match $DisplayNamePattern -and $_.UninstallString }
  }
  $entry = $entries | Select-Object -First 1
  if (-not $entry) { return $false }
  $command = $entry.UninstallString.Trim()
  if ($command -match '^"([^"]+\.exe)"\s*(.*)$' -or $command -match '^(.+?\.exe)\s*(.*)$') {
    $exe = $Matches[1]
    $arguments = $Matches[2]
  } else { throw "Comando de desinstalação inválido para $Label." }
  if ([IO.Path]::GetFileName($exe) -ieq 'msiexec.exe') {
    $exe = Join-Path $env:WINDIR 'System32\msiexec.exe'
    $arguments = $arguments -replace '(?i)(^|\s)/I(?=\s*\{)', '$1/X'
    $arguments = ($arguments -replace '(?i)(^|\s)/(force|prompt)restart(?=\s|$)', '$1') + ' /norestart'
  } else {
    $exe = [IO.Path]::GetFullPath($exe)
    $allowed = @($env:ProgramFiles, ${env:ProgramFiles(x86)}) | Where-Object { $_ -and $exe.StartsWith($_.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase) }
    if (-not $allowed -or -not (Test-Path -LiteralPath $exe -PathType Leaf)) {
      throw "O desinstalador de $Label não está em um diretório de programas esperado."
    }
  }
  if ($Label -eq 'RTSS') {
    $expectedRtss = Join-Path (Split-Path -Parent $exe) 'RTSS.exe'
    foreach ($process in @(Get-Process -Name RTSS -ErrorAction SilentlyContinue)) {
      if ($process.Path -ine $expectedRtss) { throw 'Feche a instância do RTSS que está aberta em outro caminho.' }
      [void]$process.CloseMainWindow()
      if (-not $process.WaitForExit(3000)) { Stop-Process -InputObject $process -ErrorAction Stop }
      if (-not $process.WaitForExit(5000)) { throw 'O RTSS ainda está aberto.' }
    }
  }
  $start = @{ FilePath = $exe; Wait = $true; PassThru = $true }
  if ($arguments) { $start.ArgumentList = $arguments }
  $result = Start-Process @start
  if ($result.ExitCode -notin 0,3010) { throw "$Label retornou o código $($result.ExitCode)." }
  if ($result.ExitCode -eq 3010) { $script:restartRequired = $true }
  return $true
}

function Remove-UnregisteredPawnIo {
  if (-not (Get-Service -Name PawnIO -ErrorAction SilentlyContinue)) { return }
  $registration = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Services\PawnIO' -ErrorAction SilentlyContinue
  if ($registration.DeleteFlag -eq 1) { $script:restartRequired = $true; return }

  # Use o desinstalador oficial quando o driver existe sem uma entrada no Windows.
  # O executável é baixado em Program Files, com escrita restrita a administradores.
  $programFiles = [Environment]::GetFolderPath('ProgramFiles')
  $setupDirectory = Join-Path $programFiles ('MyJarvisPawnIo-' + [guid]::NewGuid().ToString('N'))
  New-Item -ItemType Directory -Path $setupDirectory | Out-Null
  $setup = Join-Path $setupDirectory 'PawnIO_setup.exe'
  try {
    Invoke-WebRequest -UseBasicParsing -Uri 'https://github.com/namazso/PawnIO.Setup/releases/download/2.2.0/PawnIO_setup.exe' -TimeoutSec 60 -OutFile $setup
    if ((Get-FileHash -LiteralPath $setup -Algorithm SHA256).Hash -ine '1f519a22e47187f70a1379a48ca604981c4fcf694f4e65b734aaa74a9fba3032') {
      throw 'O SHA-256 do instalador PawnIO não confere.'
    }
    Import-Module (Join-Path $PSHOME 'Modules\Microsoft.PowerShell.Security\Microsoft.PowerShell.Security.psd1') -ErrorAction Stop
    if ((Get-AuthenticodeSignature -LiteralPath $setup).Status -ne 'Valid') { throw 'Assinatura do PawnIO inválida.' }
    # O programa oficial descarrega o driver e remove seu registro na ordem adequada.
    $result = Start-Process -FilePath $setup -ArgumentList '-uninstall', '-silent' -WindowStyle Hidden -Wait -PassThru
    if ($result.ExitCode -notin 0, 3010) { throw "A remoção do PawnIO retornou o código $($result.ExitCode)." }
    if ($result.ExitCode -eq 3010) { $script:restartRequired = $true }
  } finally {
    [IO.File]::Delete($setup)
    [IO.Directory]::Delete($setupDirectory, $false)
  }
}

function Get-PawnIoDriverPackage {
  Get-WindowsDriver -Online -ErrorAction Stop | Where-Object {
    $_.Driver -cmatch '^oem[0-9]+\.inf$' -and
    [IO.Path]::GetFileName($_.OriginalFileName) -ieq 'pawnio.inf' -and
    $_.ProviderName -ieq 'namazso'
  }
}

function Remove-PawnIoDriverPackage {
  $pnputil = Join-Path $env:WINDIR 'System32\pnputil.exe'
  foreach ($package in @(Get-PawnIoDriverPackage)) {
    & $pnputil /delete-driver $package.Driver /uninstall | Out-Null
    if ($LASTEXITCODE -eq 3010) { $script:restartRequired = $true }
    elseif ($LASTEXITCODE -ne 0) { throw "O Windows não removeu o pacote PawnIO (código $LASTEXITCODE)." }
  }
}

function Remove-OrphanedPawnIoService {
  $driver = Get-Service -Name PawnIO -ErrorAction SilentlyContinue
  if (-not $driver) { return }
  $registration = Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Services\PawnIO'
  if ($registration.DeleteFlag -eq 1 -or $driver.Status -ne 'Stopped') {
    $script:restartRequired = $true
    return
  }
  if ($registration.Type -ne 1) { throw 'O registro restante do PawnIO não é de um driver de kernel.' }
  $path = [Environment]::ExpandEnvironmentVariables($registration.ImagePath).Trim('"')
  if ($path.StartsWith('\SystemRoot\', [StringComparison]::OrdinalIgnoreCase)) {
    $path = Join-Path $env:WINDIR $path.Substring('\SystemRoot\'.Length)
  }
  $windows = [regex]::Escape($env:WINDIR.TrimEnd('\'))
  if ($path -notmatch ('^' + $windows + '\\system32\\(?:DriverStore\\FileRepository\\pawnio\.inf_[^\\]+|drivers)\\PawnIO\.sys$')) {
    throw 'O registro restante do PawnIO aponta para um caminho inesperado.'
  }
  & (Join-Path $env:WINDIR 'System32\sc.exe') delete PawnIO | Out-Null
  if ($LASTEXITCODE -eq 1072) { $script:restartRequired = $true }
  elseif ($LASTEXITCODE -ne 0) { throw "O Windows não removeu o registro do PawnIO (código $LASTEXITCODE)." }
  $driver.Dispose()
  if ((Get-ItemProperty -LiteralPath 'HKLM:\SYSTEM\CurrentControlSet\Services\PawnIO' -ErrorAction SilentlyContinue).DeleteFlag -eq 1) {
    $script:restartRequired = $true
  }
}

try {
  $restartRequired = $false
  if (-not $UserSid) { Disconnect-JarvisWallpaper }
  $root = [IO.Path]::GetFullPath((Join-Path $env:LOCALAPPDATA 'MyJarvisWallpaper'))
  $runtime = Join-Path $root 'Helper'
  $project = $null
  if (Test-Path -LiteralPath $runtime) {
    Assert-PlainDirectory $root
    $state = Get-Content -LiteralPath (Join-Path $runtime 'install-state.json') -Raw | ConvertFrom-Json
    if ($state.product -ne 'My Jarvis Wallpaper helper') { throw 'Marcador do helper inválido.' }
    $project = [IO.Path]::GetFullPath($state.localProject)
    if (-not $project.EndsWith('\projects\myprojects\My-Jarvis-Wallpaper', [StringComparison]::OrdinalIgnoreCase)) {
      throw 'O caminho do projeto está fora da estrutura esperada.'
    }
  }
  if (-not $project) {
    $installedProjects = @(Get-JarvisWallpaperEngineExecutable @(Get-Process wallpaper64,wallpaper32 -ErrorAction SilentlyContinue) |
      ForEach-Object { Join-Path (Split-Path -Parent $_) 'projects\myprojects\My-Jarvis-Wallpaper' } |
      Select-Object -Unique | Where-Object { Test-Path -LiteralPath $_ -PathType Container })
    if ($installedProjects.Count -gt 1) { throw 'Há mais de uma pasta do projeto. Identifique a instalação antes de remover.' }
    if ($installedProjects.Count -eq 1) { $project = $installedProjects[0] }
  }
  if ($project -and (Test-Path -LiteralPath $project)) {
    Assert-PlainDirectory $project
    $marker = Get-Content -LiteralPath (Join-Path $project '.jarvis-local-install.json') -Raw | ConvertFrom-Json
    if ($marker.product -ne 'My Jarvis Wallpaper') { throw 'Marcador visual inválido.' }
  }
  $cpuRoot = Join-Path ([Environment]::GetFolderPath('ProgramFiles')) 'MyJarvisWallpaper\CpuTelemetry'
  $service = Get-CimInstance Win32_Service -Filter "Name='MyJarvisWallpaperCpuTemperature'"
  if ($service) {
    $expected = '"' + (Join-Path $cpuRoot 'MyJarvisWallpaperCpuTemperature.exe') + '"'
    if ($service.PathName -ine $expected) { throw 'O serviço de CPU aponta para um caminho inesperado.' }
  }
  if (Test-Path -LiteralPath $cpuRoot) { Assert-PlainDirectory $cpuRoot }

  # Primeiro para o lançador, depois o filho, para evitar uma nova instância.
  foreach ($name in 'wscript.exe','powershell.exe') {
    Get-CimInstance Win32_Process -Filter ("Name='" + $name + "'") |
      Where-Object { $_.ProcessId -ne $PID -and $_.CommandLine -and ($_.CommandLine.Contains((Join-Path $runtime 'start-helper.vbs')) -or $_.CommandLine.Contains((Join-Path $runtime 'aplicacao\ColetarMetricas.ps1'))) } |
      ForEach-Object { Stop-Process -Id $_.ProcessId -ErrorAction Stop }
  }
  if ($service) {
    if ($service.State -ne 'Stopped') { Stop-Service MyJarvisWallpaperCpuTemperature -ErrorAction Stop }
    & "$env:WINDIR\System32\sc.exe" delete MyJarvisWallpaperCpuTemperature | Out-Null
    if ($LASTEXITCODE -ne 0) { throw 'O Windows não concluiu a remoção do serviço.' }
  }
  $shortcut = Join-Path ([Environment]::GetFolderPath('Startup')) 'My Jarvis Wallpaper helper.lnk'
  if (Test-Path -LiteralPath $shortcut) { Remove-Item -LiteralPath $shortcut -Force }
  if ($project -and (Test-Path -LiteralPath $project)) { Remove-Item -LiteralPath $project -Recurse -Force }
  if (Test-Path -LiteralPath $runtime) { Remove-Item -LiteralPath $runtime -Recurse -Force }
  if (Test-Path -LiteralPath $cpuRoot) { Remove-Item -LiteralPath $cpuRoot -Recurse -Force }
  foreach ($parent in $root, (Split-Path -Parent $cpuRoot)) {
    if ((Test-Path -LiteralPath $parent) -and @(Get-ChildItem -LiteralPath $parent -Force).Count -eq 0) {
      [IO.Directory]::Delete($parent, $false)
    }
  }
  $resultCode = 0
  $rtssSelected = $RemoveRtss -or (-not $FromAssistant -and (Confirm-Removal 'Também remover RTSS?'))
  $pawnSelected = $RemovePawnIo -or (-not $FromAssistant -and (Confirm-Removal 'Também remover PawnIO?'))
  if ($rtssSelected) {
    try {
      [void](Remove-OptionalTool '^RivaTuner Statistics Server' 'RTSS')
      $rtssPresent = Get-ItemProperty -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*', 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*' -ErrorAction SilentlyContinue |
        Where-Object { $_.DisplayName -match '^RivaTuner Statistics Server' }
      $rtssExe = Join-Path ${env:ProgramFiles(x86)} 'RivaTuner Statistics Server\RTSS.exe'
      if ($rtssPresent -or (Test-Path -LiteralPath $rtssExe) -or (Get-Process RTSS -ErrorAction SilentlyContinue)) { $resultCode = $resultCode -bor 2 }
    } catch { $resultCode = $resultCode -bor 2 }
  }
  $rtssRestartRequired = $restartRequired
  $restartRequired = $false
  if ($pawnSelected) {
    try {
      try {
        if (-not (Remove-OptionalTool '^PawnIO(?:\s|$)' 'PawnIO')) { Remove-UnregisteredPawnIo }
      } catch {
        Write-Warning $_.Exception.Message
      }
      $packages = @(Get-PawnIoDriverPackage)
      if ($packages -and -not $restartRequired) {
        Remove-PawnIoDriverPackage
        $packages = @(Get-PawnIoDriverPackage)
      }
      if (-not $packages -and -not $restartRequired) { Remove-OrphanedPawnIoService }
      if ($packages -or (Get-Service -Name 'PawnIO' -ErrorAction SilentlyContinue)) { $resultCode = $resultCode -bor 4 }
    } catch { $resultCode = $resultCode -bor 4 }
  }
  if ($rtssRestartRequired -or $restartRequired) { $resultCode = $resultCode -bor 8 }
  if (-not $UserSid) { Report-RemovalResult $resultCode $rtssSelected $pawnSelected }
  if ($FromAssistant -and -not $ProgressFile) { exit $resultCode }
} catch {
  Report-Removal 0 $_.Exception.Message 'error'
  [void][Windows.Forms.MessageBox]::Show("A remoção ficou incompleta: $($_.Exception.Message)", 'My Jarvis Wallpaper', 'OK', 'Error')
  exit 1
}
