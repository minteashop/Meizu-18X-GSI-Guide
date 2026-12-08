# 10_install-magisk.ps1
# 安装 Magisk (root) —— 纯 fastbootd 路线，无需 TWRP
#
# 流程：
#   1) 校验原厂 boot.img（从官方 OTA 抽取，见 docs/11-安装Magisk.md）
#   2) 推送 Magisk 工具到手机，在手机端跑 boot_patch.sh 打补丁
#   3) 拉回 new-boot.img（大小 + SHA1 双向校验，失败自动重试）
#   4) 进 fastbootd，fastboot flash boot
#   5) 重启并验证 root
#
# 用法：10_install-magisk.cmd [-BootImg <路径>] [-SkipPatch] [-SkipFlash]
#
# 注意：本文件必须以 UTF-8 **带 BOM** 保存，否则 PowerShell 5.1 会按 ANSI(GBK)
#       解码，中文字符串会把引号冲掉导致语法错误（见 docs/04-踩坑记录.md 第 3 节）。

param(
    [string]$BootImg = "",
    [string]$MagiskApk = "",
    [switch]$SkipPatch,
    [switch]$SkipFlash
)

$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot "lib\common.ps1")
Initialize-Workspace

Write-Banner "安装 Magisk (root)"

$adb = Get-AdbPath
$fb  = Get-FastbootPath
if (-not $adb) {
    Write-Err "未找到 adb.exe —— 先运行 00_install-toolchain.cmd"
    Wait-Exit; exit 1
}

# ============================================================ 1. 原厂 boot.img
Write-Step "1/5  准备原厂 boot.img"
if (-not $BootImg) {
    $cands = @(
        (Join-Path $script:FirmwareDir "boot.img"),
        (Join-Path $script:FirmwareDir "stock_boot.img")
    )
    foreach ($c in $cands) { if (Test-Path $c) { $BootImg = $c; break } }
}
if (-not $BootImg -or -not (Test-Path $BootImg)) {
    Write-Err "未找到原厂 boot.img"
    Write-Info "获取方式见 docs/11-安装Magisk.md 第 2 节："
    Write-Info "  官方 OTA (Flyme 10.5.0.0A) -> payload.bin -> payload-dumper-go -o . -p boot"
    Write-Info "  下载后把 boot.img 放到 $script:FirmwareDir"
    Wait-Exit; exit 1
}
$BootImg  = (Resolve-Path $BootImg).Path
$bootSize = (Get-Item $BootImg).Length
Write-Info ("boot.img : {0}" -f $BootImg)
Write-Info ("大小     : {0:N0} 字节" -f $bootSize)
Write-Info ("SHA256   : {0}" -f (Get-FileSha256 $BootImg))

$ser = Get-AndroidDeviceSerial
if (-not $ser) {
    Write-Err "未检测到 adb 设备"
    Write-Info "手机需已开启 USB 调试并完成授权 —— 见 docs/07-开启USB调试与连接ADB.md"
    Wait-Exit; exit 2
}
Write-Ok "设备: $ser"

# ============================================================ 2. 补丁工具
$patchDir   = Join-Path $script:ToolsDir "magiskpatch"
$patchedOut = Join-Path $script:FirmwareDir "magisk_patched.img"

if (-not $SkipPatch) {
    Write-Step "2/5  准备 Magisk 补丁工具"
    if (-not $MagiskApk) {
        $cands = @(
            (Join-Path $script:ToolsDir "Magisk-v31.1.apk"),
            (Join-Path $script:FirmwareDir "Magisk-v31.1.apk")
        )
        foreach ($c in $cands) { if (Test-Path $c) { $MagiskApk = $c; break } }
    }
    if (-not $MagiskApk -or -not (Test-Path $MagiskApk)) {
        Write-Err "未找到 Magisk APK"
        Write-Info "下载：https://github.com/topjohnwu/Magisk/releases"
        Write-Info "放到 $script:ToolsDir 后重试"
        Wait-Exit; exit 3
    }
    Write-Info ("Magisk APK : {0}" -f $MagiskApk)

    # APK 是 zip，Expand-Archive 需要 .zip 扩展名
    $zipCopy = Join-Path $script:ToolsDir "Magisk-v31.1.zip"
    if (-not (Test-Path $zipCopy) -or
        (Get-Item $zipCopy).Length -ne (Get-Item $MagiskApk).Length) {
        Copy-Item $MagiskApk $zipCopy -Force
    }
    $extract = Join-Path $script:ToolsDir "magisk_apk"
    if (Test-Path $extract) { Remove-Item $extract -Recurse -Force -ErrorAction SilentlyContinue }
    Expand-Archive $zipCopy -DestinationPath $extract -Force

    # APK 里的 lib/*.so 是 Android ELF —— Windows 执行会报"不是有效的应用程序"，
    # 所以工具推到手机上跑。
    $libSrc = Join-Path $extract "lib\arm64-v8a"
    $map = @{
        "libmagiskboot.so"  = "magiskboot"
        "libmagiskinit.so"  = "magiskinit"
        "libmagisk.so"      = "magisk"
        "libinit-ld.so"     = "init-ld"
        "libbusybox.so"     = "busybox"
    }
    New-Item -ItemType Directory -Force -Path $patchDir | Out-Null
    foreach ($k in $map.Keys) {
        $src = Join-Path $libSrc $k
        if (Test-Path $src) { Copy-Item $src (Join-Path $patchDir $map[$k]) -Force }
    }
    Copy-Item (Join-Path $extract "assets\boot_patch.sh")     (Join-Path $patchDir "boot_patch.sh") -Force
    Copy-Item (Join-Path $extract "assets\util_functions.sh") (Join-Path $patchDir "util_functions.sh") -Force
    Write-Ok "补丁工具就绪: $patchDir"

    # ======================================================== 3. 手机端打补丁
    Write-Step "3/5  在手机上打 Magisk 补丁"
    $remote = "/data/local/tmp/magiskpatch"
    & $adb -s $ser shell "rm -rf $remote; mkdir -p $remote" 2>&1 | Out-Null
    foreach ($f in (Get-ChildItem $patchDir -File)) {
        & $adb -s $ser push $f.FullName "$remote/$($f.Name)" 2>&1 | Out-Null
    }
    & $adb -s $ser push $BootImg "$remote/boot.img" 2>&1 | Out-Null
    & $adb -s $ser shell "cd $remote; chmod 755 *" 2>&1 | Out-Null

    $probe = Invoke-Native $adb @("-s", $ser, "shell", "cd $remote; ./magiskboot 2>&1 | head -1")
    if ($probe -notmatch "MagiskBoot") {
        Write-Err "手机上的 magiskboot 无法运行"
        Write-Info $probe
        Wait-Exit; exit 4
    }
    Write-Ok "magiskboot 可执行"

    $out = Invoke-Native $adb @("-s", $ser, "shell", "cd $remote; ./boot_patch.sh boot.img 2>&1")
    ($out -split "\r?\n") |
        Where-Object { $_ -match "Unpacking|Stock boot|Patching ramdisk|Repacking|abort|!" } |
        ForEach-Object { Write-Info ("  " + $_) }
    if ($out -notmatch "Repacking boot image") {
        Write-Err "boot_patch.sh 未走到 Repacking"
        Wait-Exit; exit 5
    }
    Write-Ok "补丁完成"

    # ======================================================== 4. 拉回并校验
    Write-Step "4/5  拉回 new-boot.img 并校验"
    Write-Warn "注意：产物是 new-boot.img，不是 boot.img"
    $remotePatched = "$remote/new-boot.img"
    $devSha1 = ""
    $rsha = Invoke-Native $adb @("-s", $ser, "shell", "sha1sum $remotePatched")
    if ($rsha -match "([0-9a-f]{40})") { $devSha1 = $Matches[1] }
    Write-Info ("手机 SHA1 : {0}" -f $devSha1)

    $okPull = $false
    for ($i = 1; $i -le 5; $i++) {
        Remove-Item $patchedOut -ErrorAction SilentlyContinue
        & $adb -s $ser pull $remotePatched $patchedOut 2>&1 | Out-Null
        $sz = 0
        if (Test-Path $patchedOut) { $sz = (Get-Item $patchedOut).Length }
        Write-Info ("  第 {0} 次: {1:N0} 字节" -f $i, $sz)
        if ($sz -eq $bootSize) {
            $sha1 = (Get-FileHash $patchedOut -Algorithm SHA1).Hash.ToLower()
            Write-Info ("  电脑 SHA1 : {0}" -f $sha1)
            if (-not $devSha1 -or $sha1 -eq $devSha1) { $okPull = $true; break }
            Write-Warn "SHA1 不一致，可能传输损坏，重试"
        } else {
            Write-Warn "大小不符（adb pull 被 USB 抖动截断），重试"
        }
        Start-Sleep -Seconds 2
    }
    if (-not $okPull) { Write-Err "拉取校验始终失败"; Wait-Exit; exit 6 }
    Write-Ok "magisk_patched.img 校验通过"
} else {
    Write-Warn "-SkipPatch：使用既有补丁镜像"
    if (-not (Test-Path $patchedOut)) { Write-Err "找不到 $patchedOut"; Wait-Exit; exit 6 }
}

# ============================================================ 5. fastbootd 刷入
if (-not $SkipFlash) {
    Write-Step "5/5  进 fastbootd 并刷入 boot"
    Stop-AdbServer
    & $adb reboot fastboot 2>&1 | Out-Null
    Write-Info "等待 15 秒（过早 kill adb server 会让 daemon 卡死）..."
    Start-Sleep -Seconds 15
    Stop-AdbServer
    $fbSer = Wait-ForDevice -Kind fastboot -TimeoutSec 60
    if (-not $fbSer) {
        Write-Err "未检测到 fastboot 设备"
        Write-Info "若手机停在 bootloader 界面 —— 那是 PID_D00D，Google INF 不覆盖。"
        Write-Info "请改用 fastbootd：手机进 Android 后执行 adb reboot fastboot"
        Wait-Exit; exit 7
    }
    Write-Ok "fastboot: $fbSer"

    $prod = Invoke-Native $fb @("getvar", "product")
    Write-Info ("  " + (($prod -split "\r?\n" | Where-Object { $_ -match "product:" }) -join ""))

    Write-Info "刷入 boot_a，请勿触碰数据线 ..."
    $flash = Invoke-Native $fb @("flash", "boot", $patchedOut) -TimeoutSec 600
    ($flash -split "\r?\n") |
        Where-Object { $_ -match "OKAY|FAILED|Sending|Writing|error" } |
        ForEach-Object { Write-Info ("  " + $_) }
    if ($flash -notmatch "OKAY") { Write-Err "刷入失败"; Wait-Exit; exit 8 }
    Write-Ok "boot 刷入成功"

    Invoke-Native $fb @("reboot") | Out-Null
    Start-Sleep -Seconds 45
} else {
    Write-Warn "-SkipFlash：已跳过刷入"
}

# ============================================================ 验证
Write-Step "验证"
$ser2 = Wait-ForDevice -Kind adb -TimeoutSec 90
if ($ser2) {
    $v = Invoke-Native $adb @("-s", $ser2, "shell", "magisk -v")
    Write-Info ("  magisk -v : {0}" -f (($v -split "\r?\n" | Where-Object { $_ -match "MAGISK" }) -join ""))
    $m = Invoke-Native $adb @("-s", $ser2, "shell", "ps -A -o NAME | grep magisk")
    Write-Info ("  进程      : {0}" -f (($m -split "\r?\n" | Where-Object { $_ -match "magisk" }) -join " "))
    Write-Info ""
    Write-Warn "su 报 Permission denied 不是失败，是 Magisk 策略还没授权"
    Write-Info "  1) 在手机上打开一次 Magisk 管理器 App"
    Write-Info "  2) 如弹出授权请求则允许"
    Write-Info "  3) 之后 adb shell su -c id 应返回 uid=0"
} else {
    Write-Warn "重启后未自动连上 adb，请手动检查"
}

Write-Banner "完成"
Write-Host "  后续：装 LSPosed / 修 fingerprint / 补 NFC —— 见 docs/11-安装Magisk.md 第 7 节" -ForegroundColor Green
Write-Host ""
Wait-Exit
