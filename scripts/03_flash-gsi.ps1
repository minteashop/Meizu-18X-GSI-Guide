# 03_flash-gsi.ps1
# 刷入通用系统镜像 (GSI) —— 纯 fastboot / fastbootd 流程，无需 TWRP
#
# 流程：
#   1) 进入 fastbootd（动态分区操作必须在 fastbootd 中进行）
#   2) 删除 product_a / system_ext_a 释放逻辑分区空间
#   3) fastboot flash system <gsi>.img
#   4) fastboot -w 擦数据
#   5) 刷空 vbmeta（--disable-verity --disable-verification）关闭 AVB
#   6) 重启
#
# 用法：03_flash-gsi.cmd [-Image <路径>]

param(
    [string]$Image = "",
    [switch]$SkipWipe,
    [switch]$NoVbmeta
)

$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot "lib\common.ps1")
Initialize-Workspace

Write-Banner "刷入 GSI (通用系统镜像)"

# 默认镜像查找
if (-not $Image) {
    $cands = @(
        (Join-Path $script:GsiDir "PixelOS-16.2.img"),
        (Join-Path $script:GsiDir "system.img"),
        (Join-Path $script:GsiDir "PixelExperience-13-vndklite-arm64-ab.img")
    )
    foreach ($c in $cands) { if (Test-Path $c) { $Image = $c; break } }
}
if (-not $Image -or -not (Test-Path $Image)) {
    Write-Err "未找到 GSI 镜像。请用 -Image 指定，或运行 05_download-gsi.ps1 下载。"
    Wait-Exit; exit 1
}
$Image = (Resolve-Path $Image).Path

# fastboot 不支持中文路径 -> 暂存到纯 ASCII 目录
if ($Image -match '[^\x00-\x7F]') {
    $stage = Join-Path $script:GsiDir "system.img"
    if (-not (Test-Path $stage) -or (Get-Item $stage).Length -ne (Get-Item $Image).Length) {
        Write-Info "镜像路径含中文，复制到纯 ASCII 路径 ..."
        Copy-Item $Image $stage -Force
    }
    $Image = $stage
}

$adb = Get-AdbPath
$fb  = Get-FastbootPath
$imgSize = (Get-Item $Image).Length
Write-Info "镜像 : $Image"
Write-Info ("大小 : {0} MB" -f [math]::Round($imgSize/1MB,1))

# ============================================================ 1. 进 fastbootd
Write-Step "1/6  进入 fastbootd"
Stop-AdbServer
$ser = Get-AndroidDeviceSerial
if ($ser) {
    Write-Info "adb reboot fastboot ..."
    & $adb reboot fastboot 2>&1 | Out-Null
    Start-Sleep -Seconds 15
} else {
    Write-Info "手机已在 fastboot，等待枚举 ..."
}
Stop-AdbServer
$fbSer = Wait-ForDevice -Kind fastboot -TimeoutSec 40
if (-not $fbSer) {
    Write-Err "未检测到 fastboot 设备"
    Write-Info "若手机停在 bootloader 界面而电脑看不到 -> 运行 04_install-fastboot-driver.cmd"
    Wait-Exit; exit 1
}
Write-Ok "fastboot: $fbSer"

$probe = Invoke-Native $fb @("getvar","product")
if ($probe -match 'FAILED') {
    Write-Err "fastboot 通信超时。"
    Write-Info "常见原因：USB 3.0 链路 + WinUSB 驱动同步超时。换个 USB 2.0 口或重启手机后重试。"
    Wait-Exit; exit 2
}
Write-Ok "通信正常"

# ============================================================ 2. 腾空间
Write-Step "2/6  删除逻辑分区释放空间"
Write-Info "GSI 的 system 通常大于原厂 system，需要腾出 product / system_ext"
foreach ($lp in @("product_a","system_ext_a")) {
    $r = Invoke-Native $fb @("delete-logical-partition",$lp)
    $line = ($r -split "`r?`n" | Where-Object { $_ -match 'Deleting|FAILED' }) -join ''
    if ($r -match 'FAILED') { Write-Warn "$lp -> $line" } else { Write-Ok "$lp 已删除" }
    Start-Sleep -Seconds 3
}

# ============================================================ 3. 刷 system
Write-Step "3/6  fastboot flash system"
Write-Info "传输 3GB+ 镜像，请勿触碰数据线 ..."
$sw = [Diagnostics.Stopwatch]::StartNew()
$out = Invoke-Native $fb @("flash","system",$Image) -TimeoutSec 1800
$sw.Stop()
($out -split "`r?`n") | Where-Object { $_ -match '(?i)Writing .system|OKAY|FAILED|error' } | Select-Object -Last 6 | ForEach-Object { Write-Info "  $_" }
Write-Info ("用时 {0:N0} 秒" -f $sw.Elapsed.TotalSeconds)
if ($out -notmatch '(?i)OKAY') {
    Write-Err "刷入失败。不要继续 wipe。"
    Wait-Exit; exit 3
}
Write-Ok "system.img 写入成功"

$all = Invoke-Native $fb @("getvar","all")
($all -split "`r?`n") | Where-Object { $_ -match 'partition-size:system_a:' } | ForEach-Object { Write-Info ("  " + ($_ -replace '\s+',' ').Trim()) }

# ============================================================ 4. 擦数据
if ($SkipWipe) {
    Write-Step "4/6  跳过擦数据 (-SkipWipe)"
} else {
    Write-Step "4/6  fastboot -w 擦除数据"
    $w = Invoke-Native $fb @("-w") -TimeoutSec 600
    ($w -split "`r?`n") | Where-Object { $_ -match '(?i)Erasing|OKAY|FAILED|wipe' } | Select-Object -Last 6 | ForEach-Object { Write-Info "  $_" }
    Write-Info "注意：某些机型无 cache 分区，报 'wipe task partition not found: cache' 属正常"
}

# ============================================================ 5. vbmeta
if ($NoVbmeta) {
    Write-Step "5/6  跳过 vbmeta (-NoVbmeta)"
} else {
    Write-Step "5/6  刷空 vbmeta 关闭 AVB 校验"
    $vbm = Join-Path $script:FirmwareDir "vbmeta_empty.img"
    if (-not (Test-Path $vbm)) {
        [IO.File]::WriteAllBytes($vbm, (New-Object byte[] 4096))
    }
    # vbmeta_a / vbmeta_b 是物理分区，fastbootd 里可直接刷。
    # 不要 reboot-bootloader —— 魅族 bootloader 暴露的是 PID_D00D，
    # 而 Google 最新版 android_winusb.inf 不覆盖该 PID，会变成「设备存在但无驱动」。
    $vbmetaOk = $true
    foreach ($v in @("vbmeta_a","vbmeta_b")) {
        $r = Invoke-Native $fb @("--disable-verity","--disable-verification","flash",$v,$vbm)
        $line = (($r -split "`r?`n" | Where-Object { $_ -match 'OKAY|FAILED' }) -join ' ').Trim()
        if ($r -match 'OKAY') { Write-Ok "  [$v] $line" } else { Write-Err "  [$v] $line"; $vbmetaOk = $false }
        Start-Sleep -Seconds 2
    }
    if (-not $vbmetaOk) {
        Write-Warn "部分 vbmeta 未刷成功；若开机卡住，可手动执行："
        Write-Warn "  fastboot --disable-verity --disable-verification flash vbmeta_a $vbm"
        Write-Warn "  fastboot --disable-verity --disable-verification flash vbmeta_b $vbm"
    }
}

# ============================================================ 6. 重启
Write-Step "6/6  重启"
Invoke-Native $fb @("reboot") | Out-Null
Write-Info "等待 40 秒 ..."
Start-Sleep -Seconds 40

Write-Banner "完成"
Write-Host "  ★ 首次开机请务必：不要插 SIM 卡、不要连接 WiFi" -ForegroundColor Yellow
Write-Host "    否则会卡在谷歌验证界面。" -ForegroundColor Yellow
Write-Host ""
Write-Host "  若卡在开机动画 / 验证界面，用以下命令跳过（需 USB 调试）：" -ForegroundColor Cyan
Write-Host "    adb shell settings put global device_provisioned 1"
Write-Host "    adb shell settings put global secure_user_setup_complete 1"
Write-Host "    adb shell settings put system user_setup_complete 1"
Write-Host "    adb reboot"
Write-Host ""
Wait-Exit
