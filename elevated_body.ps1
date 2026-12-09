# elevated_body.ps1 —— 管理员上下文跑完五层。每段落日志，最后输出一行 JSON。
param([string]$StageDir, [string]$UserName = 'NEV', [int]$SshPort = 2222)
$ErrorActionPreference = 'Continue'
$root = 'C:\ProgramData\Bridge'
$app = "$root\app"; $sec = "$root\secrets"; $scr = "$root\scripts"; $log = "$root\logs"
New-Item -ItemType Directory -Force $app, $sec, $scr, $log | Out-Null
$R = [ordered]@{ ok = $true; steps = [ordered]@{} }
function W($m) { Add-Content -LiteralPath "$log\elevated.log" -Value ((Get-Date -Format 'HH:mm:ss') + ' ' + $m) -Encoding UTF8 }
function Step($k, $v) { $script:R.steps[$k] = $v; W "$k = $v" }
$encBom = New-Object System.Text.UTF8Encoding($true)
W "begin user=$UserName stage=$StageDir"

# ---- 0 环境 ----
$pyw = @("$env:LOCALAPPDATA\Programs\Python\Python312\pythonw.exe",
         "C:\Users\$UserName\AppData\Local\Programs\Python\Python312\pythonw.exe") |
       Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $pyw) { $pyw = (Get-Command pythonw.exe -EA SilentlyContinue).Source }
if (-not $pyw) { Step 'python' 'MISSING'; $R.ok = $false; $R | ConvertTo-Json -Depth 5 -Compress; exit 1 }
Step 'python' $pyw

# ---- 1 停掉用户态桥接，避免双实例抢端口 ----
Get-CimInstance Win32_Process -Filter "Name='pythonw.exe'" |
  Where-Object { $_.CommandLine -match '_bridge\\pc_bridge_lite.py' } |
  ForEach-Object { Stop-Process -Id $_.ProcessId -Force -EA SilentlyContinue }
Start-Sleep 2
Step 'user_bridge_stopped' $true

# ---- 2 落执行体与令牌 ----
Copy-Item "$StageDir\pc_bridge_lite.py" $app -Force
Copy-Item "$StageDir\supervisor.py" $app -Force
Copy-Item "$StageDir\supervisor.json" $app -Force
Copy-Item "$StageDir\fd_daemon.py" $app -Force
Copy-Item "$StageDir\tokens.json" "$sec\tokens.json" -Force
Copy-Item "$StageDir\fd.key" "$root\fd.key" -Force
& icacls $sec /inheritance:r /grant 'SYSTEM:(OI)(CI)F' /grant 'BUILTIN\Administrators:(OI)(CI)F' | Out-Null
& icacls "$root\fd.key" /inheritance:r /grant 'SYSTEM:R' /grant 'BUILTIN\Administrators:R' | Out-Null
& icacls $root /inheritance:r /grant 'SYSTEM:(OI)(CI)F' /grant 'BUILTIN\Administrators:(OI)(CI)F' | Out-Null
Step 'acl' 'SYSTEM+Administrators'

# ---- 3 run_all.ps1：三端口，令牌运行时读，零字面量 ----
$runAll = @'
$ErrorActionPreference = 'Continue'
$root = 'C:\ProgramData\Bridge'
$pyw = '__PYW__'
$brg = "$root\app\pc_bridge_lite.py"
$lg = "$root\logs"
function Is-Up($p) { [bool](Get-NetTCPConnection -State Listen -LocalPort $p -EA SilentlyContinue) }
$doc = Get-Content "$root\secrets\tokens.json" -Raw -Encoding UTF8 | ConvertFrom-Json
foreach ($prop in $doc.tokens.PSObject.Properties) {
  $port = [int]$prop.Name
  if ($port -eq 18830) { continue }
  if (Is-Up $port) { continue }
  $env:MINIS_MCP_PORT = [string]$port
  $env:MINIS_MCP_TOKEN = [string]$prop.Value.token
  $env:MINIS_MCP_ROOTS = "C:\Users\__USER__"
  $env:MINIS_MCP_LOG = "$lg\bridge_$port.log"
  $env:PYTHONIOENCODING = 'utf-8'
  Start-Process -FilePath $pyw -ArgumentList ('"' + $brg + '"') -WindowStyle Hidden `
    -RedirectStandardOutput "$lg\out_$port.log" -RedirectStandardError "$lg\err_$port.log" | Out-Null
  Add-Content "$lg\run_all.log" -Value ((Get-Date -Format 'HH:mm:ss') + " START $port") -Encoding UTF8
}
'@
[IO.File]::WriteAllText("$scr\run_all.ps1", $runAll.Replace('__PYW__', $pyw).Replace('__USER__', $UserName), $encBom)
$tokCount = ([IO.File]::ReadAllText("$scr\run_all.ps1") | Select-String -Pattern 'token_urlsafe|eyJ' -AllMatches).Matches.Count
Step 'run_all_token_literals' $tokCount

# ---- 4 supervisor.json 按本机改 ----
$sj = Get-Content "$app\supervisor.json" -Raw -Encoding UTF8 | ConvertFrom-Json
$sj.launcher.script = "$scr\run_all.ps1"
$sj.log.dir = $log
[IO.File]::WriteAllText("$app\supervisor.json", ($sj | ConvertTo-Json -Depth 12), $encBom)
Step 'supervisor_conf' 'ok'

# ---- 5 计划任务：supervisor 唯一控制器 + keeper 兜底 ----
$pri = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
$actSV = New-ScheduledTaskAction -Execute $pyw -Argument ('"' + "$app\supervisor.py" + '"')
Register-ScheduledTask -TaskName 'Bridge-Supervisor' -Action $actSV -Principal $pri `
  -Trigger (New-ScheduledTaskTrigger -AtStartup) -Force | Out-Null
$keeper = @'
$p = Get-CimInstance Win32_Process -Filter "Name='pythonw.exe'" | Where-Object { $_.CommandLine -match 'supervisor.py' }
if (-not $p) {
  Add-Content 'C:\ProgramData\Bridge\logs\keeper.log' -Value ((Get-Date -Format 's') + ' MISSING -> start') -Encoding UTF8
  Start-ScheduledTask -TaskName 'Bridge-Supervisor'
}
'@
[IO.File]::WriteAllText("$app\keeper.ps1", $keeper, $encBom)
$actKP = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument ('-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + "$app\keeper.ps1" + '"')
$trgKP = New-ScheduledTaskTrigger -Once -At (Get-Date) -RepetitionInterval (New-TimeSpan -Minutes 1)
Register-ScheduledTask -TaskName 'Bridge-Keeper' -Action $actKP -Principal $pri -Trigger $trgKP -Force | Out-Null
Start-ScheduledTask -TaskName 'Bridge-Supervisor'
Start-Sleep 75
$up = @(18840, 18841, 18842) | Where-Object { Get-NetTCPConnection -State Listen -LocalPort $_ -EA SilentlyContinue }
Step 'listen' ($up -join ',')
$proc = Get-CimInstance Win32_Process -Filter "Name='pythonw.exe'" | Where-Object { $_.CommandLine -match 'pc_bridge_lite.py' }
Step 'bridge_proc' @($proc).Count

# ---- 6 SSH ----
$cap = Get-WindowsCapability -Online -Name 'OpenSSH.Server*' -EA SilentlyContinue
if ($cap -and $cap.State -ne 'Installed') {
  $null = Add-WindowsCapability -Online -Name $cap.Name
  Step 'ssh_cap' 'installed'
} else { Step 'ssh_cap' $(if ($cap) { 'already' } else { 'unavailable' }) }
if (Get-Service sshd -EA SilentlyContinue) {
  Set-Service sshd -StartupType Automatic
  $cfg = 'C:\ProgramData\ssh\sshd_config'
  Copy-Item $cfg "$cfg.bak_aylene" -Force -EA SilentlyContinue
  $lines = Get-Content $cfg -Encoding UTF8
  $mi = ($lines | Select-String -Pattern '^\s*Match\s' | Select-Object -First 1).LineNumber
  if (-not $mi) { $mi = $lines.Count + 1 }
  $head = $lines[0..($mi - 2)] | Where-Object { $_ -notmatch '^\s*(Port|PasswordAuthentication|PubkeyAuthentication|AllowUsers)\s' }
  $tail = if ($mi -le $lines.Count) { $lines[($mi - 1)..($lines.Count - 1)] } else { @() }
  $new = @($head) + @("Port $SshPort", 'PasswordAuthentication no', 'PubkeyAuthentication yes', "AllowUsers $UserName") + @($tail)
  [IO.File]::WriteAllLines($cfg, $new, (New-Object System.Text.UTF8Encoding($false)))
  $pub = (Get-Content "$StageDir\id.pub" -Raw).Trim()
  $ak = 'C:\ProgramData\ssh\administrators_authorized_keys'
  Set-Content -LiteralPath $ak -Value $pub -Encoding ascii
  & icacls $ak /inheritance:r /grant 'SYSTEM:F' /grant 'BUILTIN\Administrators:F' | Out-Null
  Start-Service sshd -EA SilentlyContinue
  Restart-Service sshd -EA SilentlyContinue
  $ip = (Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.IPAddress -notlike '127.*' -and $_.PrefixOrigin -ne 'WellKnown' } | Select-Object -First 1)
  $cidr = if ($ip) { ($ip.IPAddress -replace '\.\d+$', '.0') + '/24' } else { '192.168.1.0/24' }
  Get-NetFirewallRule -DisplayName 'Aylene-SSH-2222' -EA SilentlyContinue | Remove-NetFirewallRule
  New-NetFirewallRule -DisplayName 'Aylene-SSH-2222' -Direction Inbound -Protocol TCP -LocalPort $SshPort `
    -RemoteAddress @($cidr, '100.64.0.0/10') -Action Allow | Out-Null
  Step 'ssh' ((Get-Service sshd).Status + ' listen=' + [bool](Get-NetTCPConnection -State Listen -LocalPort $SshPort -EA SilentlyContinue))
} else { Step 'ssh' 'service_absent'; $R.ok = $false }

# ---- 7 FD ----
$base = 'D:\_bridge'
if (-not (Test-Path 'D:\')) { $base = 'C:\ProgramData\Bridge\fd' }
foreach ($n in @('inbox', 'outbox', 'state', 'state\seen', 'state\failed', 'audit', 'liveness')) {
  New-Item -ItemType Directory -Force (Join-Path $base $n) | Out-Null
}
& icacls $base /inheritance:r /grant 'SYSTEM:(OI)(CI)F' /grant 'BUILTIN\Administrators:(OI)(CI)F' | Out-Null
$fdps = @"
`$env:FD_BASE = '$base'
`$env:FD_KEY = 'C:\ProgramData\Bridge\fd.key'
`$env:PYTHONIOENCODING = 'utf-8'
& '$pyw' 'C:\ProgramData\Bridge\app\fd_daemon.py'
"@
[IO.File]::WriteAllText("$scr\run_fd.ps1", $fdps, $encBom)
$actFD = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument ('-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + "$scr\run_fd.ps1" + '"')
Register-ScheduledTask -TaskName 'Bridge-FD' -Action $actFD -Principal $pri -Trigger (New-ScheduledTaskTrigger -AtStartup) -Force | Out-Null
Start-ScheduledTask -TaskName 'Bridge-FD'
Start-Sleep 5
Step 'fd_alive' [bool](Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -match 'fd_daemon.py' })
Step 'fd_base' $base

Step 'done' (Get-Date -Format 's')
$R | ConvertTo-Json -Depth 6 -Compress
