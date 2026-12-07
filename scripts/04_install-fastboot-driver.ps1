# 04_install-fastboot-driver.ps1
# 安装 / 修复 fastboot USB 驱动
#
# 背景：
#   魅族 18X 解锁前后会暴露两个不同的 USB 接口：
#     PID_4EE0  标准 Google fastboot 接口（fastbootd 使用）
#     PID_D00D  魅族自定义 bootloader fastboot 接口
#   Google 最新版 android_winusb.inf 只覆盖 4EE0，不含 D00D。
#
# 用法：04_install-fastboot-driver.cmd

$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot "lib\common.ps1")
Initialize-Workspace

Write-Banner "fastboot USB 驱动安装 / 修复"

if (-not (Test-Administrator)) {
    Write-Warn "需要管理员权限，重新提权 ..."
    Invoke-Elevated $PSCommandPath
    exit 0
}
Write-Ok "管理员权限 OK"

$UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) Chrome/126.0 Safari/537.36"
$inf = Join-Path $script:ToolsDir "drivers\usb_driver\android_winusb.inf"

# ------------------------------------------------------------ 1. 下载
Write-Step "1/4  准备 Google android_winusb.inf"
if (-not (Test-Path $inf)) {
    $zip = Join-Path $env:TEMP "google_usb.zip"
    Write-Info "下载 ..."
    & curl.exe -sS -L --max-time 600 -o $zip -H ("User-Agent: " + $UA) `
        "https://dl.google.com/android/repository/latest_usb_driver_windows.zip"
    Expand-Archive $zip -DestinationPath (Join-Path $script:ToolsDir "drivers") -Force
}
if (-not (Test-Path $inf)) { Write-Err "未取得 android_winusb.inf"; Wait-Exit; exit 1 }
$c = Get-Content $inf -Raw
Write-Ok "INF: $inf"
foreach ($u in @("4EE0","D00D","0D02")) {
    Write-Info ("  PID_{0,-6} : {1}" -f $u, $(if ($c -match "PID_$u") {"INF 内已覆盖"} else {"INF 未覆盖（需 WinUSB 手动指派）"}))
}

# ------------------------------------------------------------ 2. 安装
Write-Step "2/4  安装 / 更新驱动"
& pnputil.exe /add-driver $inf /install 2>&1 | ForEach-Object { Write-Info "  $_" }

# ------------------------------------------------------------ 3. 重新绑定
Write-Step "3/4  重新枚举设备"
$targets = Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue |
           Where-Object { $_.InstanceId -like 'USB\VID_18D1*' }
foreach ($t in $targets) {
    Write-Info ("  移除节点: {0}  [{1}]" -f $t.FriendlyName, $t.Status)
    & pnputil.exe /remove-device $t.InstanceId 2>&1 | Out-Null
}
Start-Sleep -Seconds 2
& pnputil.exe /scan-devices 2>&1 | ForEach-Object { Write-Info "  $_" }
Start-Sleep -Seconds 5

# ------------------------------------------------------------ 4. 验证
Write-Step "4/4  验证"
$devs = Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue |
        Where-Object { $_.InstanceId -like 'USB\VID_18D1*' }
$allOk = $true
if (-not $devs) { Write-Warn "当前没有 fastboot 设备（手机不在 fastboot 模式）"; $allOk = $false }
foreach ($d in $devs) {
    Write-Info ("  {0,-10} {1}  [{2}]" -f $d.Status, $d.FriendlyName, $d.InstanceId)
    if ($d.Status -ne 'OK') { $allOk = $false }
}

Write-Banner "结果"
if ($allOk) {
    Write-Host "  所有 fastboot 接口驱动正常。" -ForegroundColor Green
} else {
    Write-Host "  仍有接口未绑定驱动。请按以下步骤手动指派 WinUSB：" -ForegroundColor Yellow
    Write-Host ""
    Write-Host "   1. 打开『设备管理器』-> 展开『其他设备』或带黄色感叹号的项" -ForegroundColor Gray
    Write-Host "   2. 右键『MEIZU 18X』->『更新驱动程序』" -ForegroundColor Gray
    Write-Host "   3. 选『浏览我的电脑』->『让我从可用驱动程序列表中选取』" -ForegroundColor Gray
    Write-Host "   4. 选『WinUSB 设备』(Microsoft 提供) -> 下一步 -> 安装" -ForegroundColor Gray
    Write-Host ""
    Write-Host "   说明：WinUSB 由 Microsoft 正式签名，可匹配任意 VID/PID，" -ForegroundColor DarkGray
    Write-Host "         是 PID_D00D（魅族 bootloader fastboot）唯一可靠方案。" -ForegroundColor DarkGray
}
Write-Host ""
Wait-Exit
