<#
.SYNOPSIS
Instala o coletor opcional de temperatura do My Jarvis Wallpaper.
.DESCRIPTION
Requer administrador x64. Confere dependências e restringe a pasta do serviço.
ReaderSid identifica o usuário com leitura da amostra de temperatura.
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory)]
  [ValidatePattern('^S-1-[0-9]+(?:-[0-9]+)+$')]
  [string]$ReaderSid
)

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSHOME 'Modules\Microsoft.PowerShell.Security\Microsoft.PowerShell.Security.psd1') -ErrorAction Stop
$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = New-Object Security.Principal.WindowsPrincipal($identity)
if (-not [Environment]::Is64BitProcess -or -not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
  throw 'Este instalador precisa de PowerShell x64 e confirmação de administrador.'
}

$serviceName = 'MyJarvisWallpaperCpuTemperature'
$programFiles = [Environment]::GetFolderPath([Environment+SpecialFolder]::ProgramFiles)
$destination = Join-Path $programFiles 'MyJarvisWallpaper\CpuTelemetry'
if ((Get-Service -Name $serviceName -ErrorAction SilentlyContinue) -or (Test-Path -LiteralPath $destination)) {
  throw 'Já existe uma instalação de temperatura do Jarvis. Preserve-a e confira o procedimento de remoção no README.'
}

$systemSid = New-Object Security.Principal.SecurityIdentifier('S-1-5-18')
$ownerSid = New-Object Security.Principal.SecurityIdentifier('S-1-5-32-544')
$userSid = New-Object Security.Principal.SecurityIdentifier($ReaderSid)
$security = New-Object Security.AccessControl.DirectorySecurity
$security.SetAccessRuleProtection($true, $false)
$security.SetOwner($ownerSid)
$inheritance = [Security.AccessControl.InheritanceFlags]'ContainerInherit, ObjectInherit'
foreach ($sid in @($systemSid, $ownerSid)) {
  $security.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new(
      $sid, 'FullControl', $inheritance, 'None', 'Allow'))
}
$security.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new(
    $userSid, 'ReadAndExecute', $inheritance, 'None', 'Allow'))

function Save-VerifiedAsset([string]$Uri, [string]$File, [string]$Sha256) {
  Invoke-WebRequest -UseBasicParsing -Uri $Uri -TimeoutSec 90 -OutFile $File
  if ((Get-FileHash -LiteralPath $File -Algorithm SHA256).Hash -ine $Sha256) {
    throw 'SHA-256 diferente do publicado para a dependência fixa.'

  }
}

$archivePath = Join-Path $destination 'LibreHardwareMonitor.zip'
$pawnSetup = Join-Path $destination 'PawnIO_setup.exe'
$serviceExe = Join-Path $destination 'MyJarvisWallpaperCpuTemperature.exe'
$createdDirectory = $false
$registeredService = $false
try {
  # Os binários são verificados e compilados em uma pasta sem escrita por usuários comuns.
  [IO.Directory]::CreateDirectory($destination, $security) | Out-Null
  $createdDirectory = $true
  $directory = Get-Item -LiteralPath $destination
  $appliedAcl = Get-Acl -LiteralPath $destination
  if (($directory.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
    -not $appliedAcl.AreAccessRulesProtected -or
    $appliedAcl.GetSecurityDescriptorSddlForm('Access') -ne $security.GetSecurityDescriptorSddlForm('Access')) {
    $createdDirectory = $false
    throw 'Não foi possível confirmar as permissões da pasta protegida do serviço.'

  }
  Save-VerifiedAsset 'https://github.com/LibreHardwareMonitor/LibreHardwareMonitor/releases/download/v0.9.6/LibreHardwareMonitor.zip' $archivePath '086d9f1b5a99e643edc2cfaaac16051685b551e4c5ac0b32a57c58c0e529c001'
  Add-Type -AssemblyName System.IO.Compression.FileSystem
  $archive = [IO.Compression.ZipFile]::OpenRead($archivePath)
  try {
    foreach ($entry in $archive.Entries) {
      if ($entry.FullName -notmatch '^[A-Za-z0-9._-]+\.dll$') {
        continue
      }
      if ($entry.Name -in 'Aga.Controls.dll', 'OxyPlot.dll', 'OxyPlot.WindowsForms.dll', 'Microsoft.Win32.TaskScheduler.dll') {
        continue
      }
      [IO.Compression.ZipFileExtensions]::ExtractToFile($entry, (Join-Path $destination $entry.Name))

    }

  }
  finally {
    $archive.Dispose()
  }

  $framework = [Runtime.InteropServices.RuntimeEnvironment]::GetRuntimeDirectory()
  $compiler = Join-Path $framework 'csc.exe'
  $library = Join-Path $destination 'LibreHardwareMonitorLib.dll'
  $repoRoot = Split-Path -Parent $PSScriptRoot
  $code = Join-Path $repoRoot 'services\cpu\CpuTemperatureService.cs'
  $serviceReference = Join-Path $framework 'System.ServiceProcess.dll'
  & $compiler /nologo /target:exe /platform:x64 /optimize+ "/reference:$library" "/reference:$serviceReference" "/out:$serviceExe" $code
  if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $serviceExe -PathType Leaf)) {
    throw 'Falha ao compilar o serviço de temperatura.'

  }

  if (-not (Get-Service -Name 'PawnIO' -ErrorAction SilentlyContinue)) {
    Save-VerifiedAsset 'https://github.com/namazso/PawnIO.Setup/releases/download/2.2.0/PawnIO_setup.exe' $pawnSetup '1f519a22e47187f70a1379a48ca604981c4fcf694f4e65b734aaa74a9fba3032'
    if ((Get-AuthenticodeSignature -LiteralPath $pawnSetup).Status -ne 'Valid') {
      throw 'O Windows não conseguiu validar a assinatura do instalador oficial do PawnIO.'

    }
    $driverSetup = Start-Process -FilePath $pawnSetup -ArgumentList '-install', '-silent' -WorkingDirectory $destination -WindowStyle Hidden -Wait -PassThru
    if ($driverSetup.ExitCode -notin 0, 3010) {
      throw "Falha ao instalar o PawnIO (código $($driverSetup.ExitCode))."
    }

  }

  New-Service -Name $serviceName -DisplayName 'My Jarvis Wallpaper · Temperatura da CPU' -BinaryPathName ('"' + $serviceExe + '"') -StartupType Automatic | Out-Null
  $registeredService = $true
  if ($driverSetup -and $driverSetup.ExitCode -eq 3010) {
    exit 3010
  }
  try {
    Start-Service -Name $serviceName
  }
  catch {
    Write-Warning 'O serviço foi registrado, mas não iniciou. Confira a instalação do driver ou o procedimento de remoção no README.'
    throw

  }
  exit 0
}
finally {
  foreach ($file in @($archivePath, $pawnSetup)) {
    if ($createdDirectory -and (Test-Path -LiteralPath $file -PathType Leaf)) {
      Remove-Item -LiteralPath $file -Force
    }

  }
  if ($createdDirectory -and -not $registeredService) {
    Get-ChildItem -LiteralPath $destination -File | Remove-Item -Force
    Remove-Item -LiteralPath $destination -Force

  }
}
