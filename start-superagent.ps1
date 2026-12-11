# 启动 D:\DS_SA 的 DeepSeek Super-agent (DSH profile: superagent, 面板地址: http://127.0.0.1:3082)
$ErrorActionPreference = "Stop"

$env:DSH_HOME = "D:\Deepseek-harness\.dsh"
$dsh = "D:\Deepseek-harness\resources\runtime\cli\bin\dsh.cmd"
$stateDir = "D:\DS_SA\.state"

if (-not (Test-Path $dsh)) {
    throw "找不到 DSH CLI: $dsh"
}
if (-not (Test-Path $stateDir)) {
    New-Item -ItemType Directory -Path $stateDir -Force | Out-Null
}

Write-Host "正在启动 dsh-superagent (profile=superagent, panel=http://127.0.0.1:3082)..." -ForegroundColor Cyan
Write-Host "打开浏览器访问 http://127.0.0.1:3082 并在左侧边栏点击 Superagent 即可进入管理面板。" -ForegroundColor Green

& $dsh --profile superagent
