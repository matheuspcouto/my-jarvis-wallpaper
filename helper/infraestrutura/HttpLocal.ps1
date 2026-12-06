# Transporte HTTP local e autenticação. Não coleta métricas.
function Write-HttpResponse($stream, [string]$status, [string]$extra = '', [string]$body = '') {
  $payload = [Text.Encoding]::UTF8.GetBytes($body)
  $header = [Text.Encoding]::ASCII.GetBytes(
    "HTTP/1.1 $status`r`nCache-Control: no-store`r`nConnection: close`r`n" +
    $extra + "Content-Length: $($payload.Length)`r`n`r`n")
  $stream.Write($header, 0, $header.Length)
  if ($payload.Length) {
    $stream.Write($payload, 0, $payload.Length)
  }
}

# Limita o tamanho do cabeçalho e o tempo gasto com um cliente antes de atender o próximo.
function Read-HttpHead($stream) {
  $deadline = [Diagnostics.Stopwatch]::StartNew()
  $buffer = New-Object byte[] 4096
  $count = 0
  while ($count -lt $buffer.Length) {
    $remaining = 500 - [int]$deadline.ElapsedMilliseconds
    if ($remaining -le 0) {
      return $null
    }
    $stream.ReadTimeout = $remaining
    $read = $stream.Read($buffer, $count, $buffer.Length - $count)
    if ($read -le 0) {
      return $null
    }
    $count += $read
    $text = [Text.Encoding]::ASCII.GetString($buffer, 0, $count)
    $end = $text.IndexOf("`r`n`r`n", [StringComparison]::Ordinal)
    if ($end -ge 0) {
      return $text.Substring(0, $end)
    }

  }
  return $null
}

function Test-PairingKey([string]$candidate, [string]$ExpectedKey) {
  if ($candidate -cnotmatch '^[a-f0-9]{64}$' -or $ExpectedKey -cnotmatch '^[a-f0-9]{64}$') {
    return $false
  }
  $diff = 0
  for ($i = 0; $i -lt 64; $i++) {
    $diff = $diff -bor ([int]$candidate[$i] -bxor [int]$ExpectedKey[$i])

  }
  return $diff -eq 0
}

# O pedido de atualização dos monitores é enfileirado para o coletor.
function Send-Response(
  $client,
  [string]$body,
  [int]$Port,
  [string]$PairingKey,
  [scriptblock]$OnMonitorRequest,
  [scriptblock]$OnFailure
) {
  try {
    $stream = $client.GetStream()
    $stream.WriteTimeout = 500
    $head = Read-HttpHead $stream
    if (-not $head) {
      Write-HttpResponse $stream '400 Bad Request'
      return
    }
    $lines = $head -split "`r`n"
    if ($lines[0] -cnotmatch '^(GET|OPTIONS) (/stats(?:\?monitores=1)?) HTTP/1\.[01]$') {
      Write-HttpResponse $stream '404 Not Found'
      return

    }
    $method = $Matches[1]
    $shouldRefreshMonitors = $Matches[2] -ceq '/stats?monitores=1'
    $headers = @{

    }
    foreach ($line in ($lines | Select-Object -Skip 1)) {
      if ($line -cnotmatch '^([A-Za-z0-9-]+):[ \t]*([^\x00-\x1f\x7f]*)$') {
        Write-HttpResponse $stream '400 Bad Request'
        return

      }
      $name = $Matches[1]
      if ($headers.ContainsKey($name)) {
        Write-HttpResponse $stream '400 Bad Request'
        return
      }
      $headers[$name] = $Matches[2].Trim()

    }
    if ($headers['Host'] -cne "127.0.0.1:$Port" -or
      ($headers.ContainsKey('Origin') -and $headers['Origin'] -cne 'null')) {
      Write-HttpResponse $stream '403 Forbidden'
      return

    }

    # O renderer abre um arquivo local, cuja origem é nula. O GET ainda exige a chave.
    $cors = ''
    if ($headers['Origin'] -ceq 'null') {
      $cors = "Access-Control-Allow-Origin: null`r`nVary: Origin`r`n"

    }
    if ($method -ceq 'OPTIONS') {
      if (-not $cors -or $headers['Access-Control-Request-Method'] -cne 'GET' -or
        $headers['Access-Control-Request-Headers'] -ine 'x-wallpaper-key') {
        Write-HttpResponse $stream '403 Forbidden'
        return

      }
      $cors += "Access-Control-Allow-Methods: GET`r`nAccess-Control-Allow-Headers: X-Wallpaper-Key`r`n"
      if ($headers['Access-Control-Request-Private-Network'] -ceq 'true') {
        $cors += "Access-Control-Allow-Private-Network: true`r`n"

      }
      Write-HttpResponse $stream '204 No Content' $cors
      return

    }
    if (-not (Test-PairingKey $headers['X-Wallpaper-Key'] $PairingKey)) {
      Write-HttpResponse $stream '403 Forbidden'
      return

    }
    if ($shouldRefreshMonitors -and $OnMonitorRequest) { & $OnMonitorRequest }
    if (-not $body) {
      Write-HttpResponse $stream '503 Service Unavailable' $cors
      return
    }
    Write-HttpResponse $stream '200 OK' ($cors + "Content-Type: application/json; charset=utf-8`r`n") $body

  }
  catch [System.IO.IOException] {
    # O cliente pode fechar a conexão ou atingir o limite de espera.

  }
  catch {
    if ($OnFailure) { & $OnFailure 'HTTP local' $_ }
  }
  finally {
    $client.Close()
  }
}

# A coleta pode esperar por drivers e WMI. A API atende em um runspace separado.
function Start-MetricsHttp([int]$Port, [string]$PairingKey, [hashtable]$State, [int]$StallSeconds, [string]$LogFile) {
  $worker = [PowerShell]::Create()
  try {
    $null = $worker.AddScript({
        param($httpSource, $port, $key, $state, $stallSeconds, $logFile)
        $ErrorActionPreference = 'Stop'
        . $httpSource
        $listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, $port)
        try {
          $listener.Start()
          $requestMonitors = { $state.RefreshMonitors = $true }
          while ($true) {
            if (([DateTime]::UtcNow - $state.LastSampleUtc).TotalSeconds -gt $stallSeconds) {
              # Reinicia junto com o coletor quando um provedor bloqueia a coleta inteira.
              try {
                [IO.File]::AppendAllText($logFile, "$(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') Coletor sem amostras. Reiniciando." + [Environment]::NewLine)
              } catch {
                # A recuperação não depende de conseguir gravar o diagnóstico.
              }
              [Environment]::Exit(1)
            }
            if ($listener.Pending()) {
              Send-Response -client $listener.AcceptTcpClient() -body $state.Body -Port $port -PairingKey $key -OnMonitorRequest $requestMonitors
            } else {
              Start-Sleep -Milliseconds 40
            }
          }
        } finally {
          $listener.Stop()
        }
      }).AddArgument($PSCommandPath).AddArgument($Port).AddArgument($PairingKey).AddArgument($State).AddArgument($StallSeconds).AddArgument($LogFile)
    return [pscustomobject]@{ Worker = $worker; Operation = $worker.BeginInvoke() }
  } catch {
    $worker.Dispose()
    throw
  }
}
