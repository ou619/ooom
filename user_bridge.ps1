# user_bridge.ps1 —— 用户身份先起桥接（不需要管理员）。
# 用途：UAC 还没点的时候，先建立一条能下命令的通道。
# 桥接跑在 %USERPROFILE%\_bridge，身份是对端登录用户，不是 SYSTEM。
$ErrorActionPreference = 'Continue'
$base = "$env:USERPROFILE\_bridge"
$stage = "$env:USERPROFILE\_bridge_stage\xingchen"
$log = Join-Path $base 'logs'
New-Item -ItemType Directory -Force $base, $log | Out-Null
Copy-Item (Join-Path $stage 'pc_bridge_lite.py') $base -Force
Copy-Item (Join-Path $stage 'tokens.json') $base -Force

$pyw = @(
  "$env:LOCALAPPDATA\Programs\Python\Python312\pythonw.exe",
  "$env:LOCALAPPDATA\Programs\Python\Python311\pythonw.exe",
  'C:\ProgramData\Bridge\runtime\pythonw.exe'
) | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $pyw) {
  $c = Get-Command pythonw.exe -ErrorAction SilentlyContinue
  if ($c) { $pyw = $c.Source }
}
if (-not $pyw) { Write-Output '{"ok":false,"err":"no_pythonw"}'; exit 1 }

$doc = Get-Content (Join-Path $base 'tokens.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$started = @()
foreach ($p in $doc.tokens.PSObject.Properties) {
  $port = [int]$p.Name
  if ($port -eq 18830) { continue }
  if (Get-NetTCPConnection -State Listen -LocalPort $port -EA SilentlyContinue) { continue }
  $env:MINIS_MCP_PORT = [string]$port
  $env:MINIS_MCP_TOKEN = [string]$p.Value.token
  $env:MINIS_MCP_ROOTS = $env:USERPROFILE
  $env:MINIS_MCP_LOG = Join-Path $log "bridge_$port.log"
  $env:PYTHONIOENCODING = 'utf-8'
  Start-Process -FilePath $pyw -ArgumentList ('"' + (Join-Path $base 'pc_bridge_lite.py') + '"') `
    -WindowStyle Hidden -RedirectStandardOutput (Join-Path $log "out_$port.log") `
    -RedirectStandardError (Join-Path $log "err_$port.log") | Out-Null
  $started += $port
}
Start-Sleep 6
$up = @(18840, 18841, 18842) | Where-Object { Get-NetTCPConnection -State Listen -LocalPort $_ -EA SilentlyContinue }
Write-Output ('{"ok":' + ($up.Count -gt 0).ToString().ToLower() + ',"pyw":' + (ConvertTo-Json $pyw) + ',"started":[' + ($started -join ',') + '],"listen":[' + ($up -join ',') + '],"roots":' + (ConvertTo-Json $env:USERPROFILE) + '}')
