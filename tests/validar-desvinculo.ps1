$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$parsed = [Management.Automation.Language.Parser]::ParseFile(
  (Join-Path $root 'scripts/uninstall.ps1'), [ref]$null, [ref]$null
)
$definition = $parsed.Find({
  param($node)
  $node -is [Management.Automation.Language.FunctionDefinitionAst] -and
    $node.Name -eq 'Get-JarvisMonitorLocation'
}, $false)
if (-not $definition) { throw 'Seletor de monitores ausente.' }
. ([scriptblock]::Create($definition.Extent.Text))

$project = 'C:\Wallpaper Engine\projects\myprojects\My-Jarvis-Wallpaper'
$config = Join-Path ([IO.Path]::GetTempPath()) ('jarvis-check-' + [guid]::NewGuid().ToString('N') + '.json')
try {
  # O indice fisico da tela pode diferir do identificador salvo no perfil.
  $selected = [ordered]@{
    Monitor0 = @{ file = 'C:/outro-wallpaper/index.html' }
    Monitor4 = @{ file = ($project.Replace('\', '/') + '/index.html') }
    Monitor7 = @{ file = ($project + '\project.json') }
    Monitor8 = @{ file = 'C:/Wallpaper Engine/projects/myprojects/My-Jarvis-Wallpaper-Test/index.html' }
  }
  @{ $env:USERNAME = @{ general = @{ wallpaperconfig = @{ selectedwallpapers = $selected } } } } |
    ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $config -Encoding UTF8
  if ((@(Get-JarvisMonitorLocation $config $project) -join ',') -cne 'Monitor4,Monitor7') {
    throw 'Desvinculo deve usar apenas os identificadores salvos para o projeto exato.'
  }
  Write-Output 'Identificadores dos monitores aprovados com dados sinteticos.'
} finally {
  [IO.File]::Delete($config)
}
