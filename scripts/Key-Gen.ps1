<#
.SYNOPSIS
Gera o par privado de desenvolvimento do My Jarvis Wallpaper.
.DESCRIPTION
Recusa sobrescrever chaves existentes. A instalação normal gera seu próprio par.
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$helper = Join-Path $repoRoot 'helper/pairing.key'
$wallpaper = Join-Path $repoRoot 'wallpaper/helper-key.js'
if ((Test-Path -LiteralPath $helper) -or (Test-Path -LiteralPath $wallpaper)) {
  throw 'Já existe um arquivo de pareamento. Preserve o par atual ou remova os dois antes de gerar uma nova chave.'
}

function Write-NewPairFile([string]$path, [string]$content) {
  $stream = [IO.File]::Open($path, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write)
  try {
    $bytes = [Text.Encoding]::ASCII.GetBytes($content)
    $stream.Write($bytes, 0, $bytes.Length)

  }
  finally {
    $stream.Dispose()
  }
}

$bytes = New-Object byte[] 32
$rng = [Security.Cryptography.RandomNumberGenerator]::Create()
try {
  $rng.GetBytes($bytes)
}
finally {
  $rng.Dispose()
}
$key = [BitConverter]::ToString($bytes).Replace('-', '').ToLowerInvariant()

Write-NewPairFile $helper $key
try {
  Write-NewPairFile $wallpaper "window.myJarvisWallpaperPairingKey = '$key';"
}
catch {
  Remove-Item -LiteralPath $helper
  throw
}
Write-Output 'Pareamento local criado.'
