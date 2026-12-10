# bootstrap.ps1 —— 一条命令接管。在 UU 远程终端里贴一次即可。
# 前置：对端已装 UU 并登录，已开 mux 会话（或直接开一个交互终端）。
# 作用：下包 → 解包 → 用户态起桥接 → 触发一次 UAC 装全套。
param(
  [string]$Repo = 'ou619/ooom',
  [string]$Branch = 'main',
  [string]$HostTag = 'mkcnb'
)
$ErrorActionPreference = 'Continue'
$ProgressPreference = 'SilentlyContinue'
function Say($m) { Write-Host "[bootstrap] $m" -ForegroundColor Cyan }

$stage = "$env:USERPROFILE\_bridge_stage"
$dir = Join-Path $stage $HostTag
New-Item -ItemType Directory -Force $dir | Out-Null
Set-Location $dir
Say "stage=$dir"

# ---- 1 拿包：三条直链依次试 ----
$urls = @(
  "https://raw.githubusercontent.com/$Repo/$Branch/packs/$HostTag.tgz",
  "https://cdn.jsdelivr.net/gh/$Repo@$Branch/packs/$HostTag.tgz",
  "https://gh-proxy.com/https://raw.githubusercontent.com/$Repo/$Branch/packs/$HostTag.tgz"
)
$ok = $false
foreach ($u in $urls) {
  Say "try $u"
  try {
    Invoke-WebRequest -Uri $u -OutFile 'pack.tgz' -UseBasicParsing -TimeoutSec 25 -ErrorAction Stop
    if ((Get-Item 'pack.tgz').Length -gt 10000) { $ok = $true; Say "got $((Get-Item 'pack.tgz').Length) bytes"; break }
  } catch { Say ("fail: " + $_.Exception.Message) }
}
if (-not $ok) { Say 'PACK_DOWNLOAD_FAILED'; exit 1 }

# ---- 2 解包 ----
tar xzf pack.tgz
if (-not (Test-Path (Join-Path $dir 'pc_bridge_lite.py'))) {
  if (Test-Path (Join-Path $dir "$HostTag\pc_bridge_lite.py")) {
    Get-ChildItem (Join-Path $dir $HostTag) | Move-Item -Destination $dir -Force
  }
}
Say ('files=' + (@(Get-ChildItem $dir -File).Count))

# ---- 3 用户态先起桥接（不需要管理员）----
if (Test-Path (Join-Path $dir 'user_bridge.ps1')) {
  Say 'starting user bridge'
  & (Join-Path $dir 'user_bridge.ps1')
}

# ---- 4 提权装全套（弹一次 UAC）----
if (Test-Path (Join-Path $dir 'elevate_install.ps1')) {
  Say 'requesting elevation - 请在弹窗上点「是」'
  & (Join-Path $dir 'elevate_install.ps1')
}
$ip2 = (Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
        Where-Object { $_.IPAddress -notlike '127.*' -and $_.PrefixOrigin -ne 'WellKnown' } |
        Select-Object -First 1).IPAddress
try { $Host.UI.RawUI.WindowTitle = 'READY ' + $ip2 + ':18840' } catch {}
Write-Host ('READY ' + $ip2 + ':18840')
Say 'BOOTSTRAP_DONE'
