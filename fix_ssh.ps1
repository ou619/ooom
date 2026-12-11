$ErrorActionPreference = 'Continue'
$logDir = Join-Path $env:USERPROFILE '_bridge\logs'
New-Item -ItemType Directory -Force $logDir | Out-Null
$log = Join-Path $logDir 'sys.log'
function W($m) { Add-Content -LiteralPath $log -Value ((Get-Date -Format 'HH:mm:ss') + ' ' + $m) -Encoding UTF8 }
W '==== ssh fix start'

$cfg = 'C:\ProgramData\ssh\sshd_config'
try {
  if (Test-Path $cfg) { Copy-Item $cfg ($cfg + '.bak_' + (Get-Date -Format 'yyMMddHHmm')) -Force -EA SilentlyContinue }
  $body = @"
Port 22
AddressFamily any
ListenAddress 0.0.0.0
PubkeyAuthentication yes
PasswordAuthentication no
PermitRootLogin prohibit-password
MaxStartups 50:30:100
MaxSessions 20
ClientAliveInterval 60
Subsystem sftp sftp-server.exe
Match Group administrators
       AuthorizedKeysFile __PROGRAMDATA__/ssh/administrators_authorized_keys
"@
  [IO.File]::WriteAllText($cfg, $body, (New-Object System.Text.UTF8Encoding $false))
  W ('cfg_written=' + (Get-Item $cfg).Length)
} catch { W ('cfg_err=' + $_.Exception.Message) }

try {
  $t = & 'C:\Windows\System32\OpenSSH\sshd.exe' -T 2>&1
  W ('sshd_T_rc=' + $LASTEXITCODE)
  if ($LASTEXITCODE -ne 0) { W ('sshd_T_out=' + (($t | Select-Object -First 5) -join ' | ')) }
} catch { W ('sshd_T_err=' + $_.Exception.Message) }

try { Start-Service sshd -ErrorAction Stop; W ('ssh_up=' + (Get-Service sshd).Status) }
catch { W ('ssh_start_err=' + $_.Exception.Message) }

try {
  $k = Join-Path 'C:\ProgramData\ssh' 'ssh_host_ed25519_key'
  if (-not (Test-Path $k)) { & ssh-keygen.exe -A 2>&1 | Out-Null; W 'keygen2=ok' }
} catch { W ('keygen2_err=' + $_.Exception.Message) }

Start-Sleep 3
$ss = try { (Get-Service sshd -EA 0).Status } catch { 'none' }
$listen = @()
try { $listen = Get-NetTCPConnection -State Listen -LocalPort 22 -EA 0 | ForEach-Object { $_.LocalAddress } } catch {}
$fdT = try { (Get-ScheduledTask -TaskName 'Bridge-FD' -EA 0).State } catch { 'none' }
$fdPid = @(Get-Process pythonw -EA 0 | Measure-Object).Count
$msg = 'final sshd=' + $ss + ' listen22=' + (($listen -join ',') ) + ' fd=' + $fdT + ' pyw=' + $fdPid
W $msg
Write-Output $msg
