# 00_install-toolchain.ps1
# 安装刷机所需全部工具链：
#   - Google platform-tools (adb / fastboot)
#   - Qualcomm QPST (fh_loader.exe / QSaharaServer.exe)
#   - Qualcomm HS-USB QDLoader 9008 驱动 (EDL)
#   - Google USB 驱动 (fastboot 接口 PID_18D1&PID_4EE0)
#
# 用法：右键 -> 使用 PowerShell 运行 / 由 00_install-toolchain.cmd 调用

$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot "lib\common.ps1")
Initialize-Workspace

Write-Banner "安装刷机工具链"

if (-not (Test-Administrator)) {
    Write-Warn "需要管理员权限，重新提权..."
    Invoke-Elevated $PSCommandPath
    exit 0
}
Write-Ok "管理员权限 OK"

$ProgressPreference = 'SilentlyContinue'
$UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) Chrome/126.0 Safari/537.36"

# ---------------------------------------------------------------- 1. platform-tools
Write-Step "1/4  Google platform-tools (adb / fastboot)"
$ptZip = Join-Path $env:TEMP "platform-tools.zip"
if (-not (Test-Path (Join-Path $script:PlatformTools "adb.exe"))) {
    Write-Info "下载中 ..."
    & curl.exe -sS -L --max-time 600 -o $ptZip -H ("User-Agent: " + $UA) `
        "https://dl.google.com/android/repository/platform-tools-latest-windows.zip"
    Expand-Archive $ptZip -DestinationPath $script:ToolsDir -Force
}
if (Test-Path (Join-Path $script:PlatformTools "adb.exe")) {
    $v = (& (Join-Path $script:PlatformTools "adb.exe") version 2>&1 | Select-Object -First 1)
    Write-Ok "platform-tools -> $script:PlatformTools   ($v)"
} else { Write-Err "platform-tools 安装失败" }

# ---------------------------------------------------------------- 2. QPST
Write-Step "2/4  Qualcomm QPST (fh_loader.exe / QSaharaServer.exe)"
if (-not (Get-QpstBinPath)) {
    $qpstZip = Join-Path $env:TEMP "QPST.zip"
    Write-Info "下载 QPST 2.7.474 ..."
    & curl.exe -sS -L --max-time 900 -o $qpstZip -H ("User-Agent: " + $UA) `
        "https://qpsttool.com/wp-content/uploads/QPST_2.7.474.zip"
    Expand-Archive $qpstZip -DestinationPath $script:QPSTDir -Force
    $exe = Get-ChildItem $script:QPSTDir -Recurse -Filter "QPST.2.7.474.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($exe) {
        Write-Info "运行 QPST 安装程序（GUI）-> 一路 Next / Install / Finish"
        Start-Process $exe.FullName -Wait
    }
}
$qpstBin = Get-QpstBinPath
if ($qpstBin) { Write-Ok "QPST -> $qpstBin" }
else { Write-Warn "未找到 QPST，可手动安装后重跑本脚本" }

# ---------------------------------------------------------------- 3. 9008 驱动
Write-Step "3/4  Qualcomm HS-USB QDLoader 9008 驱动 (EDL 模式)"
$drvExe = Get-ChildItem (Join-Path $script:ToolsDir "drivers") -Recurse -Filter "*64bit_Setup.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $drvExe) {
    $drvZip = Join-Path $env:TEMP "qd9008.zip"
    Write-Info "下载驱动 ..."
    & curl.exe -sS -L --max-time 600 -o $drvZip -H ("User-Agent: " + $UA) `
        "https://qdloader9008.com/wp-content/uploads/Qualcomm-HS-USB-QDLoader-9008-Driver.zip"
    $drvDir = Join-Path $script:ToolsDir "drivers"
    Expand-Archive $drvZip -DestinationPath $drvDir -Force
    $drvExe = Get-ChildItem $drvDir -Recurse -Filter "*64bit_Setup.exe" -ErrorAction SilentlyContinue | Select-Object -First 1
}
if ($drvExe) {
    Write-Info "安装驱动（GUI）-> Next / Next / Install / Finish"
    Start-Process $drvExe.FullName -Wait
    Write-Ok "9008 驱动安装流程结束"
} else { Write-Warn "未找到驱动安装包，可手动安装" }

# ---------------------------------------------------------------- 4. fastboot 驱动
Write-Step "4/4  Google USB 驱动 (fastboot 接口)"
$usbInf = Join-Path $script:ToolsDir "drivers\usb_driver\android_winusb.inf"
if (-not (Test-Path $usbInf)) {
    $usbZip = Join-Path $env:TEMP "google_usb.zip"
    Write-Info "下载 Google USB 驱动 ..."
    & curl.exe -sS -L --max-time 600 -o $usbZip -H ("User-Agent: " + $UA) `
        "https://dl.google.com/android/repository/latest_usb_driver_windows.zip"
    Expand-Archive $usbZip -DestinationPath (Join-Path $script:ToolsDir "drivers") -Force
}
if (Test-Path $usbInf) {
    Write-Info "安装 android_winusb.inf ..."
    & pnputil.exe /add-driver $usbInf /install 2>&1 | ForEach-Object { Write-Info "  $_" }
    Write-Ok "fastboot 驱动就绪（VID_18D1&PID_4EE0）"
} else { Write-Warn "未找到 android_winusb.inf" }

Write-Banner "工具链安装完成"
Write-Host "  工作目录 : $script:WorkDir" -ForegroundColor Cyan
Write-Host "  下一步   : 运行 02_unlock-bl.cmd 解锁 Bootloader" -ForegroundColor Cyan
Write-Host ""
Wait-Exit
