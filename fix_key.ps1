$ErrorActionPreference = 'Continue'
$logDir = Join-Path $env:USERPROFILE '_bridge\logs'
New-Item -ItemType Directory -Force $logDir | Out-Null
$log = Join-Path $logDir 'verify.log'
function W($m) { Add-Content -LiteralPath $log -Value ((Get-Date -Format 'HH:mm:ss') + ' ' + $m) -Encoding UTF8 }
W '==== keyfix start'

$stage = Join-Path $env:USERPROFILE '_bridge_stage\mkcnb'
$pubfile = Join-Path $stage 'id.pub'
W ('pub_exists=' + (Test-Path $pubfile))
$pub = ''
if (Test-Path $pubfile) { $pub = (Get-Content $pubfile -Raw).Trim() }
W ('pub_len=' + $pub.Length)

$adm = 'C:\ProgramData\ssh\administrators_authorized_keys'
if ($pub.Length -gt 20) {
  try {
    [IO.File]::WriteAllText($adm, $pub + "`r`n", (New-Object System.Text.ASCIIEncoding))
    W ('written=' + (Get-Item $adm).Length)
  } catch { W ('write_err=' + $_.Exception.Message) }
  try {
    & icacls $adm /inheritance:r /grant 'SYSTEM:F' /grant 'BUILTIN\Administrators:F' | Out-Null
    W 'acl_ok'
  } catch { W ('acl_err=' + $_.Exception.Message) }
  # 同时放进用户自己的 .ssh，双保险
  try {
    $ush = Join-Path $env:USERPROFILE '.ssh'
    New-Item -ItemType Directory -Force $ush | Out-Null
    $uak = Join-Path $ush 'authorized_keys'
    [IO.File]::WriteAllText($uak, $pub + "`r`n", (New-Object System.Text.ASCIIEncoding))
    W ('userkey=' + (Get-Item $uak).Length)
  } catch { W ('userkey_err=' + $_.Exception.Message) }
} else {
  W 'NO_PUBKEY'
}

try { Restart-Service sshd -Force -EA Stop; W ('sshd=' + (Get-Service sshd).Status) } catch { W ('restart_err=' + $_.Exception.Message) }
Start-Sleep 3
W ('final_keysize=' + (Get-Item $adm).Length)
W ('final_sshd=' + [string](Get-Service sshd -EA 0).Status)
W '==== keyfix end'
Write-Output 'KEYFIX_DONE'
