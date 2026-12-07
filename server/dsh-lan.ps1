# 让手机在局域网里用上电脑上的 DSH。
#
# 为什么需要这个脚本：`dsh web` 默认只绑 127.0.0.1，而且必须带 `--trusted-host`
# 才认局域网来的请求；它每次启动还会生成一个新的 token，只认带 `?token=` 的那次
# 访问。少一项，手机上看到的就是「连不上」或者 401。
#
# 用法（在仓库根目录）：
#   powershell -ExecutionPolicy Bypass -File server\dsh-lan.ps1
#   powershell -File server\dsh-lan.ps1 -Port 3091 -OpenFirewall
#
# 参数：
#   -Port         监听端口，默认 3091
#   -Ip           指定网卡地址；不给就自己找「有默认路由」的那块网卡
#   -OpenFirewall 尝试加一条入站规则（需要管理员；失败只提示，不中断）
#   -NoToken      不打印 token（给日志/截图用）

[CmdletBinding()]
param(
  [int]$Port = 3091,
  [string]$Ip = '',
  [switch]$OpenFirewall,
  [switch]$NoToken
)

$ErrorActionPreference = 'Stop'

function Find-LanIp {
  # 有默认路由的网卡，才是手机能到达的那张。
  try {
    $idx = (Get-NetRoute -DestinationPrefix '0.0.0.0/0' -ErrorAction Stop |
      Sort-Object -Property RouteMetric |
      Select-Object -First 1).ifIndex
    $addr = Get-NetIPAddress -AddressFamily IPv4 -InterfaceIndex $idx -ErrorAction Stop |
      Where-Object { $_.IPAddress -notlike '169.254.*' } |
      Select-Object -First 1
    if ($addr) { return $addr.IPAddress }
  } catch { }
  # 退回：挑第一个私有网段地址，跳过虚拟网卡常见的 192.168.128.x。
  $all = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue |
    Where-Object { $_.IPAddress -notlike '127.*' -and $_.IPAddress -notlike '169.254.*' }
  $pref = $all | Where-Object { $_.IPAddress -like '192.168.*' -or $_.IPAddress -like '10.*' -or $_.IPAddress -like '172.1[6-9].*' -or $_.IPAddress -like '172.2[0-9].*' -or $_.IPAddress -like '172.3[0-1].*' }
  $pick = ($pref | Where-Object { $_.IPAddress -notlike '192.168.128.*' } | Select-Object -First 1)
  if (-not $pick) { $pick = $pref | Select-Object -First 1 }
  if ($pick) { return $pick.IPAddress }
  return ''
}

if (-not (Get-Command dsh -ErrorAction SilentlyContinue)) {
  Write-Host '找不到 dsh 命令。先 npm i -g @deepseek-ai/dsh，或者把 dsh 加进 PATH。' -ForegroundColor Red
  exit 1
}
if (-not $Ip) { $Ip = Find-LanIp }
if (-not $Ip) {
  Write-Host '没找到局域网地址。用 -Ip 192.168.x.x 手动指定。' -ForegroundColor Red
  exit 1
}

$authority = "${Ip}:${Port}"
Write-Host "网卡地址：$Ip" -ForegroundColor DarkGray
Write-Host "端口：$Port" -ForegroundColor DarkGray

# 防火墙：入站不放行，手机那边就是「连接超时」，这一步最容易被忽略。
try {
  $existing = Get-NetFirewallRule -DisplayName "DSH LAN $Port" -ErrorAction SilentlyContinue
  if (-not $existing) {
    New-NetFirewallRule -DisplayName "DSH LAN $Port" -Direction Inbound -Action Allow `
      -Protocol TCP -LocalPort $Port -Profile Private -ErrorAction Stop | Out-Null
    Write-Host "已加入站规则：TCP $Port（仅专用网络）" -ForegroundColor Green
  } else {
    Write-Host "入站规则已存在：TCP $Port" -ForegroundColor DarkGray
  }
} catch {
  Write-Host '没加成防火墙规则（多半没管理员权限）。用管理员开一个 PowerShell 跑这条：' -ForegroundColor Yellow
  Write-Host "  New-NetFirewallRule -DisplayName 'DSH LAN $Port' -Direction Inbound -Action Allow -Protocol TCP -LocalPort $Port -Profile Private" -ForegroundColor Yellow
}

$log = Join-Path $env:TEMP "dsh-lan-$Port.log"
if (Test-Path $log) { Remove-Item $log -Force }

$dshArgs = @('--profile', 'web', '--host', $Ip, '--port', "$Port", '--no-open', '--trusted-host', $authority)
Write-Host "启动：dsh $($dshArgs -join ' ')" -ForegroundColor DarkGray

# npm 装的 dsh 是 .cmd 外壳，Start-Process 直接拉会报「不是有效的 Win32 程序」，
# 得借 cmd.exe 转一手。
# PowerShell 里 `dsh` 会被解析成 dsh.ps1，cmd 里是 dsh.cmd——两个都不是 exe。
# 优先拿 .cmd 那个外壳，用 cmd.exe 起。
$dshExe = (where.exe dsh 2>$null | Where-Object { $_ -match '\.cmd$' } | Select-Object -First 1)
if (-not $dshExe) { $dshExe = (Get-Command dsh).Source }
$redirect = @{
  RedirectStandardOutput = $log
  RedirectStandardError  = "$log.err"
}
if ($dshExe -notmatch '\.exe$') {
  $proc = Start-Process -FilePath $env:ComSpec `
    -ArgumentList (@('/c', "`"$dshExe`"") + $dshArgs) -PassThru -NoNewWindow @redirect
} else {
  $proc = Start-Process -FilePath $dshExe -ArgumentList $dshArgs -PassThru -NoNewWindow @redirect
}

# 等它把带 token 的那行打出来（通常 3~10 秒）。
# 注意：dsh 把「listening on ...」和 URL 都写 stderr，别把 stderr 有内容当成失败。
$token = ''
$deadline = (Get-Date).AddSeconds(45)
while ((Get-Date) -lt $deadline) {
  Start-Sleep -Milliseconds 500
  foreach ($f in @($log, "$log.err")) {
    if (-not (Test-Path $f)) { continue }
    $hit = Select-String -Path $f -Pattern 'token=([A-Za-z0-9_\-]+)' -ErrorAction SilentlyContinue |
      Select-Object -First 1
    if ($hit) { $token = $hit.Matches[0].Groups[1].Value; break }
  }
  if ($token) { break }
  if ($proc.HasExited) { break }
}

if (-not $token) {
  Write-Host '没等到 token。日志在：' -ForegroundColor Red
  Write-Host "  $log / $log.err" -ForegroundColor Red
  if (Test-Path "$log.err") { Get-Content "$log.err" -Tail 20 }
  exit 1
}

$url = "http://$authority/?token=$token"
Write-Host ''
Write-Host '============ 手机上填这个地址 ============' -ForegroundColor Cyan
if ($NoToken) {
  Write-Host "http://$authority/?token=<已隐藏>" -ForegroundColor Cyan
} else {
  Write-Host $url -ForegroundColor Cyan
  try { Set-Clipboard -Value $url; Write-Host '（已复制到剪贴板）' -ForegroundColor DarkGray } catch { }
}
Write-Host '=========================================' -ForegroundColor Cyan
Write-Host ''
Write-Host '在 App 里：设置 → 指挥台 →「电脑的 DSH 网页」，粘进去打开。' -ForegroundColor DarkGray
Write-Host '会话列表、继续聊，都在那个页面里（和电脑上看到的是同一套）。' -ForegroundColor DarkGray
Write-Host 'token 每次启动都会变；关掉窗口就等于关了这台机器上的 DSH。' -ForegroundColor DarkGray
Write-Host ''

Wait-Process -Id $proc.Id
