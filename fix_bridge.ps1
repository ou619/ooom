$ErrorActionPreference='Continue'
$base = Join-Path $env:USERPROFILE '_bridge'
$py = Join-Path $env:LOCALAPPDATA 'Programs\Python\Python312\pythonw.exe'
if(-not (Test-Path $py)){ $py = Join-Path $env:LOCALAPPDATA 'Programs\Python\Python312\python.exe' }
$log = Join-Path $base 'logs'
New-Item -ItemType Directory -Force $log | Out-Null
$doc = Get-Content (Join-Path $base 'tokens.json') -Raw -Encoding UTF8 | ConvertFrom-Json
foreach($p in $doc.tokens.PSObject.Properties){
  $port = 0
  if(-not [int]::TryParse($p.Name, [ref]$port)){ continue }
  if($port -lt 18840 -or $port -gt 18842){ continue }
  $env:MINIS_MCP_PORT = [string]$port
  $env:MINIS_MCP_TOKEN = [string]$p.Value.token
  $env:MINIS_MCP_ROOTS = $env:USERPROFILE
  $env:MINIS_MCP_LOG = Join-Path $log ('bridge_' + $port + '.log')
  $env:PYTHONIOENCODING = 'utf-8'
  Start-Process -FilePath $py -ArgumentList (Join-Path $base 'pc_bridge_lite.py') -WindowStyle Hidden
  Write-Output ('started ' + $port)
}
Start-Sleep 5
$listen = @()
foreach($pr in 18840,18841,18842){
  $c = New-Object Net.Sockets.TcpClient
  try { $c.Connect('127.0.0.1', $pr); $listen += [string]$pr } catch {}
  $c.Close()
}
Write-Output ('{"listen":[' + ($listen -join ',') + ']}')
