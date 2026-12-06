$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $root 'helper/infraestrutura/HttpLocal.ps1')

$probe = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback, 0)
$probe.Start()
$port = $probe.LocalEndpoint.Port
$probe.Stop()
$key = 'b1234567' * 8
$state = [hashtable]::Synchronized(@{
    Body = ''
    RefreshMonitors = $false
    LastSampleUtc = [DateTime]::UtcNow
  })
$log = Join-Path ([IO.Path]::GetTempPath()) ('jarvis-http-' + [guid]::NewGuid().ToString('N') + '.log')
$http = Start-MetricsHttp -Port $port -PairingKey $key -State $state -StallSeconds 45 -LogFile $log
$url = "http://127.0.0.1:$port/stats"
$headers = @{ 'X-Wallpaper-Key' = $key; Origin = 'null' }

function Assert-HttpStatus([int]$Expected, [hashtable]$Headers) {
  try {
    $request = Invoke-WebRequest -Uri $url -Headers $Headers -TimeoutSec 2 -UseBasicParsing
    $status = [int]$request.StatusCode
  } catch [Net.WebException] {
    if (-not $_.Exception.Response) { throw }
    $status = [int]$_.Exception.Response.StatusCode
  }
  if ($status -ne $Expected) { throw "HTTP $status recebido; esperado $Expected." }
}

try {
  for ($attempt = 0; $attempt -lt 50; $attempt++) {
    $client = [Net.Sockets.TcpClient]::new()
    try { $client.Connect([Net.IPAddress]::Loopback, $port); break }
    catch [Net.Sockets.SocketException] { Start-Sleep -Milliseconds 100 }
    finally { $client.Dispose() }
  }
  Assert-HttpStatus 503 $headers
  $state.Body = @{ ts = 123; displays = @('monitor sintético') } | ConvertTo-Json -Compress
  Assert-HttpStatus 403 @{}
  $response = Invoke-RestMethod -Uri ($url + '?monitores=1') -Headers $headers -TimeoutSec 2
  if ($response.ts -ne 123 -or -not $state.RefreshMonitors) {
    throw 'A API deve responder com a amostra disponível e enfileirar a releitura de monitores.'
  }
  Write-Output 'API em paralelo, autenticação e espera pela amostra aprovadas.'
} finally {
  $http.Worker.Stop()
  $http.Worker.Dispose()
  [IO.File]::Delete($log)
}
