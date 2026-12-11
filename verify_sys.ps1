$ErrorActionPreference = 'Continue'
$logDir = Join-Path $env:USERPROFILE '_bridge\logs'
New-Item -ItemType Directory -Force $logDir | Out-Null
$log = Join-Path $logDir 'verify.log'
function W($m) { Add-Content -LiteralPath $log -Value ((Get-Date -Format 'HH:mm:ss') + ' ' + $m) -Encoding UTF8 }
W '==== verify start'

# 1 supervisor
try { Start-ScheduledTask -TaskName 'Bridge-Supervisor' -EA Stop; W 'sv_start=ok' } catch { W ('sv_start_err=' + $_.Exception.Message) }
Start-Sleep 4
W ('sv_state=' + [string](Get-ScheduledTask -TaskName 'Bridge-Supervisor' -EA 0).State)

# 2 FD 收件测试
try {
  $fd = 'C:\ProgramData\Bridge\fd'
  $inbox = Join-Path $fd 'inbox'
  $probe = Join-Path $inbox '_ping_verify.txt'
  Set-Content -LiteralPath $probe -Value 'ping' -Encoding ASCII
  Start-Sleep 6
  W ('inbox_probe_left=' + (Test-Path $probe))
  $aud = @(Get-ChildItem (Join-Path $fd 'audit') -EA 0)
  W ('audit_files=' + $aud.Count)
  $st = @(Get-ChildItem (Join-Path $fd 'state') -Recurse -EA 0)
  W ('state_files=' + $st.Count)
} catch { W ('fd_test_err=' + $_.Exception.Message) }
W ('fd_state=' + [string](Get-ScheduledTask -TaskName 'Bridge-FD' -EA 0).State)
W ('pyw_count=' + @(Get-Process pythonw -EA 0).Count)

# 3 sshd
W ('sshd=' + [string](Get-Service sshd -EA 0).Status)
try {
  $k = 'C:\ProgramData\ssh\administrators_authorized_keys'
  W ('keysize=' + (Get-Item $k).Length)
  W ('acl=' + ((& icacls $k) -join ' ; '))
} catch { W ('key_err=' + $_.Exception.Message) }
$l22 = @()
try { $l22 = Get-NetTCPConnection -State Listen -LocalPort 22 -EA 0 | ForEach-Object { $_.LocalAddress } } catch {}
W ('listen22=' + ($l22 -join ','))

# 4 桥接端口
$br = @()
try { $br = Get-NetTCPConnection -State Listen -EA 0 | Where-Object { $_.LocalPort -ge 18830 -and $_.LocalPort -le 18860 } | ForEach-Object { $_.LocalAddress + ':' + $_.LocalPort } } catch {}
W ('bridge_listen=' + ($br -join ','))

W '==== verify end'
Write-Output 'VERIFY_DONE'
