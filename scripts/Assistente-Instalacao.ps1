<#
.SYNOPSIS
Interface Windows para instalar o Jarvis e acompanhar suas etapas.
.DESCRIPTION
Executa o instalador em processo separado e recebe eventos locais de progresso.
As integrações opcionais mantêm seus próprios assistentes e a autorização UAC.
#>
[CmdletBinding()]
param([switch]$IniciarAgora, [string]$RtssInstallerPath, [switch]$Desinstalar)

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()

$form = New-Object Windows.Forms.Form
$form.Text = 'Instalação — My Jarvis Wallpaper'
$form.Size = New-Object Drawing.Size(700, 550)
$form.MinimumSize = $form.Size
$form.StartPosition = 'CenterScreen'
$form.Font = New-Object Drawing.Font('Segoe UI', 10)
$form.BackColor = [Drawing.Color]::White
$layout = New-Object Windows.Forms.TableLayoutPanel
$layout.Dock = 'Fill'
$layout.Padding = New-Object Windows.Forms.Padding(24)
$layout.ColumnCount = 1
$layout.RowCount = 7
foreach ($height in 40, 55, 32, 40, 32) {
  [void]$layout.RowStyles.Add((New-Object Windows.Forms.RowStyle('Absolute', $height)))
}
[void]$layout.RowStyles.Add((New-Object Windows.Forms.RowStyle('Percent', 100)))
[void]$layout.RowStyles.Add((New-Object Windows.Forms.RowStyle('Absolute', 50)))
$form.Controls.Add($layout)

$title = New-Object Windows.Forms.Label
$title.Text = 'My Jarvis Wallpaper'
$title.Font = New-Object Drawing.Font('Segoe UI', 18, [Drawing.FontStyle]::Bold)
$title.AutoSize = $true
$layout.Controls.Add($title, 0, 0)
$status = New-Object Windows.Forms.Label
$status.Text = 'Instale o wallpaper e o helper. Se já estiverem instalados, a conexão será verificada sem criar cópias.'
$status.Dock = 'Fill'
$layout.Controls.Add($status, 0, 1)
$fps = New-Object Windows.Forms.CheckBox
$fps.Text = 'Configurar FPS com RTSS (download automático quando necessário)'
$fps.Checked = $true
$fps.AutoSize = $true
$layout.Controls.Add($fps, 0, 2)
$cpu = New-Object Windows.Forms.CheckBox
$cpu.Text = 'Instalar temperatura da CPU (driver e autorização do Windows)'
$cpu.Checked = $true
$cpu.AutoSize = $true
$layout.Controls.Add($cpu, 0, 3)
$progress = New-Object Windows.Forms.ProgressBar
$progress.Dock = 'Fill'
$layout.Controls.Add($progress, 0, 4)
$log = New-Object Windows.Forms.TextBox
$log.Multiline = $true
$log.ReadOnly = $true
$log.ScrollBars = 'Vertical'
$log.Dock = 'Fill'
$log.BackColor = [Drawing.Color]::WhiteSmoke
$layout.Controls.Add($log, 0, 5)
$buttons = New-Object Windows.Forms.FlowLayoutPanel
$buttons.Dock = 'Fill'
$buttons.FlowDirection = 'RightToLeft'
$buttons.Padding = New-Object Windows.Forms.Padding(0, 10, 0, 0)
$close = New-Object Windows.Forms.Button
$close.Text = 'Fechar'
$close.AutoSize = $true
$start = New-Object Windows.Forms.Button
$start.Text = 'Instalar / verificar'
$start.AutoSize = $true
if ($Desinstalar) {
  $form.Text = 'Desinstalação — My Jarvis Wallpaper'
  $status.Text = 'Remove o wallpaper, o helper e o serviço de temperatura do Jarvis. Selecione também as dependências que deseja remover.'
  $fps.Text = 'Encerrar e remover o RTSS'
  $cpu.Text = 'Remover o driver PawnIO'
  $fps.Checked = $false
  $cpu.Checked = $false
  $start.Text = 'Desinstalar'
}
$buttons.Controls.AddRange(@($close, $start))
$layout.Controls.Add($buttons, 0, 6)
$form.AcceptButton = $start

$script:worker = $null
$script:eventIndex = 0
$script:lastStatus = ''
$script:lastPercent = 0
$timer = New-Object Windows.Forms.Timer
$timer.Interval = 300

$start.Add_Click({
  try {
    if ($script:worker) { $script:worker.Dispose() }
    $script:runDirectory = Join-Path ([IO.Path]::GetTempPath()) ('MyJarvisSetup-' + [guid]::NewGuid().ToString('N'))
    [void][IO.Directory]::CreateDirectory($script:runDirectory)
    $script:eventsFile = Join-Path $script:runDirectory 'progress.jsonl'
    $script:eventIndex = 0
    $script:lastStatus = ''
    $script:lastPercent = 0
    $progress.Value = 0
    $log.Clear()
    $log.AppendText('Diagnóstico local: ' + $script:runDirectory + [Environment]::NewLine)
    $scriptName = if ($Desinstalar) { 'uninstall.ps1' } else { 'install.ps1' }
    $arguments = '-NoProfile -ExecutionPolicy Bypass -STA -File "' + (Join-Path $PSScriptRoot $scriptName) + '" -ProgressFile "' + $script:eventsFile + '"'
    if ($Desinstalar) {
      if ($fps.Checked) { $arguments += ' -RemoveRtss' }
      if ($cpu.Checked) { $arguments += ' -RemovePawnIo' }
    } else {
      if (Test-Path -LiteralPath (Join-Path $env:LOCALAPPDATA 'MyJarvisWallpaper\Helper\install-state.json')) {
        $arguments += ' -ConfigureInstalled'
      }
      if ($fps.Checked) { $arguments += ' -GuideTelemetry' }
      if ($fps.Checked -and $RtssInstallerPath) { $arguments += ' -RtssInstallerPath "' + $RtssInstallerPath + '"' }
      if ($cpu.Checked) { $arguments += ' -InstallCpuTemperature' } else { $arguments += ' -SkipCpuTemperature' }
    }
    $start.Enabled = $false
    $fps.Enabled = $false
    $cpu.Enabled = $false
    $status.Text = 'Iniciando. Confira também as solicitações do Windows e dos instaladores externos.'
    $script:worker = Start-Process -FilePath (Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe') -ArgumentList $arguments -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $script:runDirectory 'output.log') -RedirectStandardError (Join-Path $script:runDirectory 'error.log')
    $timer.Start()
  }
  catch {
    $status.Text = 'Não foi possível iniciar a operação.'
    $log.AppendText(($_.Exception.Message -replace '(?i)[a-f0-9]{64}', '[valor protegido]') + [Environment]::NewLine)
    $start.Enabled = $true
    $fps.Enabled = $true
    $cpu.Enabled = $true
  }
})

$timer.Add_Tick({
  try {
    if (Test-Path -LiteralPath $script:eventsFile) {
      $lines = [IO.File]::ReadAllLines($script:eventsFile)
      while ($script:eventIndex -lt $lines.Length) {
        # Uma linha parcialmente escrita será relida no próximo ciclo.
        try { $event = $lines[$script:eventIndex] | ConvertFrom-Json -ErrorAction Stop } catch { break }
        $script:eventIndex++
        $script:lastStatus = $event.status
        $script:lastPercent = [int]$event.percent
        $progress.Value = [Math]::Max(0, [Math]::Min(100, $script:lastPercent))
        $status.Text = $event.message
        $log.AppendText($event.message + [Environment]::NewLine)
      }
    }
    if ($script:worker.HasExited) {
      $timer.Stop()
      $script:worker.WaitForExit()
      $exitCode = $script:worker.ExitCode
      if ($script:lastStatus -eq 'error') {
        # O evento já exibe a mensagem em português; a pilha fica no arquivo de diagnóstico.
        if ($null -ne $exitCode) { $log.AppendText('Código de saída: ' + $exitCode + [Environment]::NewLine) }
      } elseif (($null -ne $exitCode -and $exitCode -ne 0) -or $script:lastPercent -ne 100) {
        $status.Text = 'A operação não foi concluída. Confira os detalhes abaixo.'
        $details = [IO.File]::ReadAllText((Join-Path $script:runDirectory 'error.log'))
        $log.AppendText(($details -replace '(?i)[a-f0-9]{64}', '[valor protegido]') + [Environment]::NewLine)
        if ($null -ne $exitCode) { $log.AppendText('Código de saída: ' + $exitCode + [Environment]::NewLine) }
      }
      $start.Enabled = $true
      $fps.Enabled = $true
      $cpu.Enabled = $true
    }
  }
  catch {
    $timer.Stop()
    $status.Text = 'Não foi possível acompanhar o progresso. Confira o diagnóstico local.'
    $log.AppendText(($_.Exception.Message -replace '(?i)[a-f0-9]{64}', '[valor protegido]') + [Environment]::NewLine)
  }
})
$close.Add_Click({ $form.Close() })
$form.Add_FormClosing({
  param($sender, $eventArgs)
  if ($script:worker -and -not $script:worker.HasExited) {
    $eventArgs.Cancel = $true
    [void][Windows.Forms.MessageBox]::Show('Conclua ou cancele a etapa no assistente externo antes de fechar.', 'Instalação em andamento', 'OK', 'Information')
  }
})
$form.Add_Shown({ if ($IniciarAgora) { $start.PerformClick() } })
try { [void]$form.ShowDialog() }
finally {
  $timer.Dispose()
  $form.Dispose()
  if ($script:worker) { $script:worker.Dispose() }
}
