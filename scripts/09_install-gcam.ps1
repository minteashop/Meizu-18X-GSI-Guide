# 09_install-gcam.ps1
# 在 Meizu 18X (PixelOS GSI) 上安装 Google Camera 移植版 (GCam)
#
# 为什么需要移植版：
#   Play 商店里的官方 Google 相机只对 Pixel 设备开放，非 Pixel 上
#   无法安装 / 无法运行。社区把 GCam 改造成了可运行在其它机型上的版本。
#
# 本脚本使用 BSG 的 MGC 9.4.103 移植版（celsoazevedo 推荐稳定版）
#
# 用法：
#   09_install-gcam.ps1                       # 默认装 MGC 变体
#   09_install-gcam.ps1 -Variant ENG          # 换包名变体（冲突时用）
#   09_install-gcam.ps1 -Variant snap         # Qualcomm 原生 snapcam 包名
#   09_install-gcam.ps1 -Uninstall            # 卸载

param(
    [ValidateSet("MGC","ENG","snap","meitu","aweme")]
    [string]$Variant = "MGC",
    [switch]$Uninstall,
    [switch]$SkipLaunch
)

$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot "lib\common.ps1")
Initialize-Workspace

$GcamDir = Join-Path $script:WorkDir "gcam"
New-Item -ItemType Directory -Force -Path $GcamDir | Out-Null

$Ver = "9.4.103_V42"
$PkgMap = @{
    MGC   = "com.android.MGC_9_4_103"
    ENG   = "com.google.android.GoogleCameraEng"
    snap  = "org.codeaurora.snapcam"
    meitu = "com.meitu.meiyancamera"
    aweme = "com.ss.android.ugc.aweme"
}
$Pkg = $PkgMap[$Variant]

$adb = Get-AdbPath
if (-not $adb) { Write-Err "找不到 adb，请先运行 00_install-toolchain.cmd"; Wait-Exit; exit 1 }

Write-Banner "安装 Google Camera (BSG MGC $Ver)"

# ---------------------------------------------------------------- 卸载
if ($Uninstall) {
    Write-Step "卸载 GCam"
    foreach ($k in $PkgMap.Keys) {
        $p = $PkgMap[$k]
        $r = & $adb shell "pm list packages $p" 2>&1 | Out-String
        if ($r -match [regex]::Escape($p)) {
            & $adb uninstall $p 2>&1 | ForEach-Object { Write-Info "  $_" }
            Write-Ok "已卸载 $p"
        }
    }
    Write-Banner "完成"
    Wait-Exit; exit 0
}

# ---------------------------------------------------------------- 设备检查
Write-Step "1/5  设备检查"
$ser = Get-AndroidDeviceSerial
if (-not $ser) {
    Write-Err "没有已授权的 adb 设备"
    Write-Info "请开启 USB 调试：设置 → 关于手机 → 版本号 连点 7 次 → 系统 → 开发者选项 → USB调试"
    Write-Info "详见 docs\07-开启USB调试与连接ADB.md"
    Wait-Exit; exit 1
}
Write-Ok "设备: $ser"

$sdk = (& $adb shell "getprop ro.build.version.sdk" 2>&1 | Out-String).Trim()
$model = (& $adb shell "getprop ro.product.model" 2>&1 | Out-String).Trim()
Write-Info "  机型: $model   SDK: $sdk"

# 相机能力检查
Write-Step "2/5  相机 HAL 能力检查"
$cam = & $adb shell "dumpsys media.camera 2>/dev/null" 2>&1 | Out-String
# 注意：dumpsys 里是 byte[1] 数组，实际输出形如 "[3 ]"（带空格）
$levels = [regex]::Matches($cam, 'android\.info\.supportedHardwareLevel[^\r\n]*\r?\n\s*\[\s*(\d)\s*\]')
$levelNames = @{ "0"="LEGACY"; "1"="LIMITED"; "2"="FULL"; "3"="LEVEL_3" }
$maxLevel = 0
$levelFound = $false
foreach ($m in $levels) {
    $v = [int]$m.Groups[1].Value
    $levelFound = $true
    if ($v -gt $maxLevel) { $maxLevel = $v }
}
$caps = ""
if ($cam -match 'android\.request\.availableCapabilities[^\r\n]*\r?\n\s*\[([^\]]*)\]') { $caps = $Matches[1] }

$ncam = 0
if ($cam -match 'Number of camera devices:\s*(\d+)') { $ncam = [int]$Matches[1] }

Write-Info ("  相机数量        : {0}" -f $ncam)
if ($levelFound) {
    Write-Info ("  硬件支持等级    : {0} ({1})" -f $maxLevel, $levelNames[[string]$maxLevel])
} else {
    Write-Warn "  未能解析 supportedHardwareLevel，按 RAW/BURST 能力判定"
    $maxLevel = if ($caps -match 'RAW') { 2 } else { 1 }
}
Write-Info ("  关键能力        : {0}" -f ($caps -replace '\s+', ' ').Trim())

$okLevel = $maxLevel -ge 2
$okRaw   = $caps -match 'RAW'
$okBurst = $caps -match 'BURST_CAPTURE'
if ($okLevel) { Write-Ok "硬件等级 >= FULL，GCam 可用" } else { Write-Warn "硬件等级偏低，GCam 可能受限（需 LIMITED 以上）" }
if ($okRaw)   { Write-Ok "支持 RAW" }
if ($okBurst) { Write-Ok "支持 BURST_CAPTURE" }
if (-not ($okLevel -and $okRaw)) {
    Write-Warn "本机可能无法正常使用 GCam 的高级功能，仍可尝试安装"
}

# ---------------------------------------------------------------- 下载
Write-Step "3/5  下载 GCam $Ver ($Variant)"
$apk = Join-Path $GcamDir "MGC_${Ver}_$Variant.apk"
if ((Test-Path $apk) -and ((Get-Item $apk).Length -gt 200MB)) {
    Write-Ok "已有缓存: $apk"
} else {
    $UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) Chrome/126.0 Safari/537.36"
    $url = "https://1-dontsharethislink.celsoazevedo.com/file/filesc/MGC_${Ver}_$Variant.apk"
    Write-Info "  URL: $url"
    Write-Info "  约 300 MB，请等待 ..."
    $sw = [Diagnostics.Stopwatch]::StartNew()
    & curl.exe -sS -L --max-time 1800 --retry 3 --retry-delay 3 `
        -H ("User-Agent: " + $UA) -H "Referer: https://www.celsoazevedo.com/" `
        -o $apk $url 2>&1 | Out-Null
    $sw.Stop()
    if (-not (Test-Path $apk)) { Write-Err "下载失败"; Wait-Exit; exit 2 }
    Write-Ok ("下载完成 {0} MB / {1:N0} 秒" -f [math]::Round((Get-Item $apk).Length/1MB, 2), $sw.Elapsed.TotalSeconds)
}

# 完整性校验
$fs = [IO.File]::OpenRead($apk)
$sig = New-Object byte[] 4
$null = $fs.Read($sig, 0, 4)
$fs.Close()
if (-not ($sig[0] -eq 0x50 -and $sig[1] -eq 0x4B -and $sig[2] -eq 0x03 -and $sig[3] -eq 0x04)) {
    Write-Err "下载的文件不是有效 APK（缺少 ZIP 头）"; Wait-Exit; exit 2
}
Write-Ok "APK 完整性校验通过"

# ---------------------------------------------------------------- 安装
Write-Step "4/5  安装"
Write-Info "  包名: $Pkg"
$sw = [Diagnostics.Stopwatch]::StartNew()
$out = & $adb install -r -g $apk 2>&1 | Out-String
$sw.Stop()
($out -split "`r?`n") | Where-Object { $_ -match 'Success|Failure|Error|INSTALL_' } | ForEach-Object { Write-Info "  $($_.Trim())" }
if ($out -notmatch 'Success') {
    Write-Err "安装失败"
    Write-Info "  若是签名冲突，先运行: 09_install-gcam.ps1 -Uninstall"
    Write-Info "  若是包名冲突，换变体: -Variant ENG / -Variant snap"
    Wait-Exit; exit 3
}
Write-Ok ("安装成功 ({0:N0} 秒)" -f $sw.Elapsed.TotalSeconds)

$info = & $adb shell "dumpsys package $Pkg" 2>&1 | Out-String
foreach ($k in @("versionName", "versionCode", "targetSdk", "minSdk")) {
    if ($info -match "$k=([\w\.]+)") { Write-Info ("  {0,-12} = {1}" -f $k, $Matches[1]) }
}
$granted = ([regex]::Matches($info, 'android\.permission\.[A-Z_]+: granted=true')).Count
Write-Info ("  已授予权限  = {0} 项" -f $granted)

# ---------------------------------------------------------------- 启动
if ($SkipLaunch) { Write-Step "5/5  跳过启动 (-SkipLaunch)" }
else {
    Write-Step "5/5  启动 GCam"
    & $adb shell "input keyevent KEYCODE_WAKEUP" 2>&1 | Out-Null
    Start-Sleep -Seconds 1
    & $adb logcat -c 2>&1 | Out-Null
    & $adb shell "am start -n $Pkg/com.android.camera.CameraLauncher" 2>&1 | ForEach-Object { Write-Info "  $_" }
    Start-Sleep -Seconds 6
    $pidNow = (& $adb shell "pidof $Pkg" 2>&1 | Out-String).Trim()
    if ($pidNow) { Write-Ok "GCam 进程运行中 (PID $pidNow)" } else { Write-Warn "进程未存活，可能被系统回收或崩溃" }
    $log = & $adb logcat -d -v brief 2>&1 | Out-String
    if ($log -match 'CameraService::connect.*' + [regex]::Escape($Pkg)) { Write-Ok "已成功打开相机 HAL" }
    if ($log -match 'FATAL EXCEPTION') { Write-Err "检测到崩溃，请查看: adb logcat -d | more" }
}

Write-Banner "完成"
Write-Host "  包名 : $Pkg" -ForegroundColor Cyan
Write-Host "  桌面 : 找到「相机 / Camera」图标即可使用" -ForegroundColor Cyan
Write-Host "" 
Write-Host "  提示：" -ForegroundColor Yellow
Write-Host "    · 首次启动若黑屏/闪退，先清后台再开一次" -ForegroundColor Gray
Write-Host "    · 相机画质不佳 → 导入配置 XML（docs/10-安装谷歌相机.md）" -ForegroundColor Gray
Write-Host "    · 想换包名变体 → -Variant ENG / snap / meitu / aweme" -ForegroundColor Gray
Write-Host "    · 卸载 → -Uninstall" -ForegroundColor Gray
Write-Host ""
Wait-Exit
