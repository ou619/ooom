$ErrorActionPreference = 'Continue'
$logDir = Join-Path $env:USERPROFILE '_bridge\logs'
New-Item -ItemType Directory -Force $logDir | Out-Null
$log = Join-Path $logDir 'sys.log'
function W($m) { Add-Content -LiteralPath $log -Value ((Get-Date -Format 'HH:mm:ss') + ' ' + $m) -Encoding UTF8 }
W ('==== start who=' + [Security.Principal.WindowsIdentity]::GetCurrent().Name)

$root = 'C:\ProgramData\Bridge'
$app = Join-Path $root 'app'
$scr = Join-Path $root 'scripts'
New-Item -ItemType Directory -Force $app, $scr, (Join-Path $root 'logs') | Out-Null

$stage = Join-Path $env:USERPROFILE '_bridge_stage\mkcnb'
$pyw = Join-Path $env:LOCALAPPDATA 'Programs\Python\Python312\pythonw.exe'
if (-not (Test-Path $pyw)) { $pyw = Join-Path $env:LOCALAPPDATA 'Programs\Python\Python312\python.exe' }
W ('pyw=' + $pyw + ' exists=' + (Test-Path $pyw))

# ---------- 1 SSH ----------
try {
  $svc = Get-Service sshd -ErrorAction Stop
  W ('sshd_state=' + $svc.Status)
} catch { W ('sshd_missing=' + $_.Exception.Message) }
try { Set-Service sshd -StartupType Automatic -ErrorAction Stop; W 'ssh_auto=ok' } catch { W ('ssh_auto_err=' + $_.Exception.Message) }
try {
  $keydir = Join-Path $root 'ssh'
  New-Item -ItemType Directory -Force $keydir | Out-Null
  Start-Service sshd -ErrorAction Stop
  W ('ssh_start=' + (Get-Service sshd).Status)
} catch {
  W ('ssh_start_err=' + $_.Exception.Message)
  try { & ssh-keygen.exe -A 2>&1 | Out-Null; W 'keygen=ok' } catch { W ('keygen_err=' + $_.Exception.Message) }
  try { Start-Service sshd -ErrorAction SilentlyContinue; W ('ssh_retry=' + (Get-Service sshd).Status) } catch { W ('ssh_retry_err=' + $_.Exception.Message) }
}
try {
  New-NetFirewallRule -DisplayName 'Bridge-SSH-22' -Direction Inbound -Protocol TCP -LocalPort 22 -Action Allow -EA SilentlyContinue | Out-Null
  W 'fw22=ok'
} catch { W ('fw_err=' + $_.Exception.Message) }
try {
  $adm = 'C:\ProgramData\ssh\administrators_authorized_keys'
  $pub = (Get-Content (Join-Path $stage 'id.pub') -Raw -EA SilentlyContinue)
  if ($pub) {
    $pub = $pub.Trim()
    if (Test-Path $adm) {
      $cur = Get-Content $adm -Raw -EA SilentlyContinue
      if ($cur -notlike "*$pub*") { Add-Content -LiteralPath $adm -Value $pub -Encoding ASCII }
    } else {
      Set-Content -LiteralPath $adm -Value $pub -Encoding ASCII
      & icacls $adm /inheritance:r /grant 'SYSTEM:F' /grant 'BUILTIN\Administrators:F' | Out-Null
    }
    W ('pubkey=' + $pub.Substring(0, [Math]::Min(30, $pub.Length)))
  } else { W 'pubkey=missing' }
} catch { W ('pubkey_err=' + $_.Exception.Message) }

# ---------- 2 FD ----------
try {
  $fd = Join-Path $root 'fd'
  foreach ($n in @('inbox','outbox','state','state\seen','state\failed','audit','liveness')) {
    New-Item -ItemType Directory -Force (Join-Path $fd $n) | Out-Null
  }
  & icacls $fd /inheritance:r /grant 'SYSTEM:(OI)(CI)F' /grant 'BUILTIN\Administrators:(OI)(CI)F' | Out-Null
  Copy-Item (Join-Path $stage 'fd_daemon.py') $app -Force -EA SilentlyContinue
  Copy-Item (Join-Path $stage 'fd.key') $root -Force -EA SilentlyContinue
  if (Test-Path (Join-Path $root 'fd.key')) { & icacls (Join-Path $root 'fd.key') /inheritance:r /grant 'SYSTEM:R' /grant 'BUILTIN\Administrators:R' | Out-Null }
  $runfd = Join-Path $scr 'run_fd.ps1'
  $txt = "`$env:FD_ROOT = '$fd'`r`n`$env:FD_KEY_PATH = '$root\fd.key'`r`n`$env:PYTHONIOENCODING = 'utf-8'`r`n& '$pyw' '$app\fd_daemon.py'`r`n"
  [IO.File]::WriteAllText($runfd, $txt, (New-Object System.Text.UTF8Encoding $true))
  $act = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument ('-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $runfd + '"')
  $pri = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
  Register-ScheduledTask -TaskName 'Bridge-FD' -Action $act -Principal $pri -Trigger (New-ScheduledTaskTrigger -AtStartup) -Force | Out-Null
  Start-ScheduledTask -TaskName 'Bridge-FD'
  W 'fd_task=ok'
} catch { W ('fd_err=' + $_.Exception.Message) }

# ---------- 3 Supervisor ----------
try {
  Copy-Item (Join-Path $stage 'supervisor.py') $app -Force -EA SilentlyContinue
  Copy-Item (Join-Path $stage 'supervisor.json') $root -Force -EA SilentlyContinue
  $actsv = New-ScheduledTaskAction -Execute $pyw -Argument ('"' + (Join-Path $app 'supervisor.py') + '"')
  $pri = New-ScheduledTaskPrincipal -UserId 'SYSTEM' -LogonType ServiceAccount -RunLevel Highest
  Register-ScheduledTask -TaskName 'Bridge-Supervisor' -Action $actsv -Principal $pri -Trigger (New-ScheduledTaskTrigger -AtStartup) -Force | Out-Null
  W 'sv_task=ok'
} catch { W ('sv_err=' + $_.Exception.Message) }

Start-Sleep 4
$ss = try { (Get-Service sshd -EA 0).Status } catch { 'none' }
$fds = try { (Get-ScheduledTask -TaskName 'Bridge-FD' -EA 0).State } catch { 'none' }
$svs = try { (Get-ScheduledTask -TaskName 'Bridge-Supervisor' -EA 0).State } catch { 'none' }
$msg = 'final sshd=' + $ss + ' fd=' + $fds + ' supervisor=' + $svs
W $msg
Write-Output $msg
