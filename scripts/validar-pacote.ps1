[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$sourceDirectories = 'scripts', 'tests', 'helper', 'wallpaper', 'services'
$files = $sourceDirectories | ForEach-Object {
  Get-ChildItem -LiteralPath (Join-Path $root $_) -File -Recurse
}

$installAst = $null
foreach ($file in $files | Where-Object Extension -EQ '.ps1') {
  $parseErrors = $null
  $ast = [Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$null, [ref]$parseErrors)
  if ($parseErrors) { throw ($parseErrors | Out-String) }
  if ($file.FullName -eq (Join-Path $PSScriptRoot 'install.ps1')) { $installAst = $ast }
}

foreach ($file in $files | Where-Object Extension -In '.js', '.mjs') {
  & node --check $file.FullName
  if ($LASTEXITCODE) { throw "JavaScript invalido: $($file.Name)" }
}

function Read-PackageEntries([string]$Variable) {
  $assignment = $installAst.Find({
    param($node)
    $node -is [Management.Automation.Language.AssignmentStatementAst] -and
      $node.Left.Extent.Text -ceq $Variable
  }, $false)
  if (-not $assignment) { throw "Lista de instalacao ausente: $Variable" }
  # Le os literais da AST sem executar o instalador.
  $assignment.Right.Expression.SafeGetValue()
}

function Assert-PackageFiles([string]$Directory, [string[]]$Entries) {
  $base = [IO.Path]::GetFullPath((Join-Path $root $Directory)).TrimEnd('\') + '\'
  foreach ($entry in $Entries) {
    $target = [IO.Path]::GetFullPath((Join-Path $base $entry))
    if (-not $target.StartsWith($base, [StringComparison]::OrdinalIgnoreCase) -or
      -not (Test-Path -LiteralPath $target -PathType Leaf)) { throw "Arquivo invalido no pacote: $Directory/$entry" }
  }
}

$package = Get-Content -LiteralPath (Join-Path $root 'package.json') -Raw -Encoding UTF8 | ConvertFrom-Json
if ($package.version -isnot [string] -or $package.version -cnotmatch '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$') {
  throw 'Versao invalida no package.json.'
}
$project = Get-Content -LiteralPath (Join-Path $root 'wallpaper/project.json') -Raw -Encoding UTF8 | ConvertFrom-Json
if ($project.type -ne 'web' -or -not $project.file -or -not $project.preview) {
  throw 'O project.json precisa descrever um wallpaper web com pagina e miniatura.'
}
$visualFiles = @(Read-PackageEntries '$wallpaperFiles')
$helperFiles = @(Read-PackageEntries '$helperFiles')
Assert-PackageFiles 'wallpaper' $visualFiles
Assert-PackageFiles 'helper' $helperFiles

$html = Get-Content -LiteralPath (Join-Path $root ('wallpaper/' + $project.file)) -Raw -Encoding UTF8
$references = [regex]::Matches($html, '(?i)<(?:script|link)\b[^>]*?\s(?:src|href)="([^"]+)"') |
  ForEach-Object { $_.Groups[1].Value }
foreach ($entry in @('project.json', $project.file, $project.preview) + $references) {
  # O arquivo de pareamento e gerado no destino pelo instalador.
  if ($entry -ceq 'helper-key.js') { continue }
  if ($entry -cnotin $visualFiles) { throw "Referencia visual fora do pacote: $entry" }
}

foreach ($entry in 'install.vbs', 'uninstall.vbs') {
  $launcher = Get-Content -LiteralPath (Join-Path $root $entry) -Raw
  if ($launcher -notmatch 'scripts\\Assistente-Instalacao\.ps1' -or
    ($launcher -match '\s-Desinstalar\b') -ne ($entry -eq 'uninstall.vbs')) {
    throw "Destino inesperado no lancador: $entry"
  }
}

Write-Output 'Sintaxe PowerShell/JavaScript, JSON, referencias e pacote aprovados.'
