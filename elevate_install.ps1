# elevate_install.ps1 —— 由用户触发一次 UAC，之后以管理员跑完全部五层。
# 用法（普通用户身份）：powershell -ExecutionPolicy Bypass -File elevate_install.ps1
# 它会 Start-Process -Verb RunAs 自己一次，真正干活的是 elevated_body.ps1。
$ErrorActionPreference = 'Continue'
$stage = "$env:USERPROFILE\_bridge_stage\xingchen"
$log = "$env:USERPROFILE\_bridge\logs"
New-Item -ItemType Directory -Force $log | Out-Null
$flag = Join-Path $log 'elevated.start'
Set-Content -LiteralPath $flag -Value (Get-Date -Format 's') -Encoding UTF8
$p = Start-Process -FilePath 'powershell.exe' -Verb RunAs -PassThru -ArgumentList @(
  '-NoProfile', '-ExecutionPolicy', 'Bypass',
  '-File', (Join-Path $stage 'elevated_body.ps1'),
  '-StageDir', $stage,
  '-UserName', $env:USERNAME
)
Write-Output ('{"launched":true,"pid":' + $p.Id + '}')
