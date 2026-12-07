# 01_check-device.ps1
# 设备体检：采集全部关键属性、分区表、BL 状态，判断是否满足刷机前置条件
# 用法：01_check-device.cmd

$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot "lib\common.ps1")
Initialize-Workspace

Write-Banner "魅族 18X (M2172) 设备体检"

$adb = Get-AdbPath
if (-not $adb) { Write-Err "找不到 adb"; Wait-Exit; exit 1 }

# ---------- USB 层诊断（不需要手机配合就能判断问题在哪） ----------
Write-Step "0/5  USB 接口状态诊断"
$usbDevs = @(Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue |
             Where-Object { $_.InstanceId -like 'USB\VID_2A45*' -or $_.InstanceId -like 'USB\VID_18D1*' })
if ($usbDevs.Count -eq 0) {
    Write-Warn "完全没有检测到 USB\VID_2A45 / VID_18D1 设备"
    Write-Info "  -> 换数据线 / 换 USB 口（优先 USB 2.0）/ 检查充电状态"
} else {
    foreach ($u in $usbDevs) {
        $svc = (Get-PnpDeviceProperty -InstanceId $u.InstanceId -KeyName 'DEVPKEY_Device_Service' -ErrorAction SilentlyContinue).Data
        Write-Info ("  {0,-42} [{1}] {2}" -f $u.InstanceId, $u.Status, $svc)
        if ($u.InstanceId -like 'USB\VID_2A45&PID_2008*') {
            Write-Warn "    -> 纯 MTP 单功能设备，说明手机端『USB 调试』未开启"
            Write-Info "    -> 正确路径：设置 → 关于手机 → 版本号 连点 7 次 → 返回 → 系统 → 开发者选项 → USB调试"
            Write-Info "    -> 找不到就用设置顶部搜索框搜『开发者』；也可改用『无线调试』"
        }
        elseif ($u.InstanceId -like 'USB\VID_2A45&PID_0C02*') {
            Write-Ok "    -> MTP+ADB 复合设备已就绪，若 adb 仍空请检查授权弹窗 / USB 模式"
        }
        elseif ($u.InstanceId -like 'USB\VID_18D1*') {
            Write-Info "    -> fastboot 接口（fastbootd = PID_4EE0，魅族 bootloader = PID_D00D）"
        }
    }
}

$ser = Get-AndroidDeviceSerial
if (-not $ser) {
    Write-Err "没有已授权的 adb 设备"
    Write-Info "手机需已开启『开发者选项 -> USB 调试』并在弹窗点『始终允许』"
    Write-Info "注意：开发者选项默认隐藏，需先在『关于手机』连点版本号 7 次解锁"
    Write-Info "详见 docs\07-开启USB调试与连接ADB.md"
    Wait-Exit; exit 1
}
Write-Ok "设备已连接: $ser"

function Prop([string]$name) {
    return ((& $adb shell "getprop $name" 2>&1 | Out-String).Trim())
}

Write-Step "1/5  设备属性"
$rows = @(
  @("机型",       "ro.product.model"),
  @("厂商",       "ro.product.manufacturer"),
  @("代号",       "ro.product.device"),
  @("产品名",     "ro.product.name"),
  @("平台",       "ro.board.platform"),
  @("硬件",       "ro.hardware"),
  @("架构",       "ro.product.cpu.abi"),
  @("系统",       "ro.build.display.id"),
  @("Android",    "ro.build.version.release"),
  @("SDK",        "ro.build.version.sdk"),
  @("安全补丁",    "ro.build.version.security_patch"),
  @("构建指纹",   "ro.build.fingerprint"),
  @("Treble",     "ro.treble.enabled"),
  @("VNDK",       "ro.vndk.version"),
  @("A/B",        "ro.build.ab_update"),
  @("槽位",       "ro.boot.slot_suffix"),
  @("虚拟A/B",    "ro.virtual_ab.enabled"),
  @("动态分区",   "ro.boot.dynamic_partitions"),
  @("BL锁定",     "ro.boot.flash.locked"),
  @("OEM解锁",    "sys.oem_unlock_allowed"),
  @("BL解锁",     "ro.boot.bl_unlock"),
  @("魅族BL锁",   "ro.meizu.bl_unlock"),
  @("验证状态",   "ro.boot.verifiedbootstate"),
  @("SELinux",    "ro.build.selinux")
)
foreach ($r in $rows) {
    Write-Info ("{0,-12} {1,-30} = {2}" -f $r[0], $r[1], (Prop $r[1]))
}

Write-Step "2/5  分区表"
$parts = (& $adb shell "ls -l /dev/block/by-name/ 2>/dev/null" 2>&1 | Out-String)
$names = @()
foreach ($line in ($parts -split "`r?`n")) {
    # 形如： lrwxrwxrwx 1 root root 15 1970-01-01 08:00 abl_a -> /dev/block/sde1
    if ($line -match '->\s*(/dev/block/\S+)\s*$') {
        $target = $Matches[1]
        $left = ($line -split '->')[0].Trim()
        $tokens = @($left -split '\s+' | Where-Object { $_ })
        if ($tokens.Count -ge 1) {
            $nm = $tokens[-1]
            if ($nm -and $nm -notmatch '^[ld-][rwx-]') {
                $names += [pscustomobject]@{ Name = $nm; Target = $target }
            }
        }
    }
}
Write-Info ("共 {0} 个分区" -f (Get-Count $names))
foreach ($n in ($names | Sort-Object Name)) { Write-Info ("  {0,-26} -> {1}" -f $n.Name, $n.Target) }

Write-Step "3/5  系统分区容量"
(& $adb shell "df -h /data /vendor /odm /system_ext /product 2>/dev/null" 2>&1) | ForEach-Object {
    $s = [string]$_
    if ($s -match 'Filesystem' -or $s -match '^/dev/') { Write-Info ("  " + $s.Trim()) }
}

Write-Step "4/5  前置条件判定"
$treble = (Prop "ro.treble.enabled")
$virt   = (Prop "ro.virtual_ab.enabled")
$dyn    = (Prop "ro.boot.dynamic_partitions")
$vendorBoot = (Get-Count ($names | Where-Object { $_.Name -match '^vendor_boot' }))
# 解锁状态：优先用 TEE 可信判据；ro.boot.flash.locked 在 GSI 下不可信
$kbVm  = (Prop "ro.keymaster.xxx.vbmeta_state")
$kbSt  = (Prop "ro.keymaster.xxx.verifiedbootstate")
$blUn  = (Prop "ro.boot.bl_unlock")
$isUnlocked = ($kbVm -eq 'unlocked' -or $kbSt -eq 'orange' -or $blUn -eq '1')

Write-Info ("Treble 支持      : {0}  {1}" -f $treble, $(if($treble -eq 'true'){"-> 可刷 GSI"}else{"-> 不能刷 GSI"}))
Write-Info ("Bootloader       : {0}" -f $(if($isUnlocked){"已解锁"}else{"已锁定"}))
if ($isUnlocked) {
    Write-Ok ("  TEE 判据: vbmeta_state={0} verifiedbootstate={1}" -f $kbVm, $kbSt)
} else {
    Write-Warn "  需先解锁，运行 02_unlock-bl.cmd"
}
Write-Info ("  ro.boot.flash.locked = {0}   <- GSI 下不可信，忽略" -f (Prop "ro.boot.flash.locked"))
Write-Info ("虚拟 A/B         : {0}  {1}" -f $virt, $(if($virt -eq 'true'){"-> 必须进 fastbootd 并 -w 擦数据"}else{"-> 普通 A/B"}))
Write-Info ("动态分区         : {0}" -f $dyn)
Write-Info ("vendor_boot 分区 : {0}" -f $(if($vendorBoot -gt 0){"存在 ($vendorBoot 个)"}else{"不存在（单 ramdisk，厂商 boot.img 可直接带起 GSI）"}))

$dataLine = ""
foreach ($line in ((& $adb shell "df -h /data 2>/dev/null" 2>&1) | Out-String) -split "`r?`n") {
    if ($line -match '^/dev/') { $dataLine = $line.Trim() }
}
Write-Info ("/data 容量       : {0}" -f $dataLine)
Write-Info "GSI system.img 通常 ~3.3GB，需 delete-logical-partition product_a / system_ext_a 腾空间"

Write-Step "5/5  GSI 运行状态验证"
$ver = (Prop "ro.custom.version")
if (-not $ver) { $ver = (Prop "ro.build.display.id") }
Write-Info ("  系统名称 : {0}" -f $ver)
Write-Info ("  构建 ID  : {0}" -f (Prop "ro.build.display.id"))
Write-Info ("  Android  : {0}  (SDK {1})" -f (Prop "ro.build.version.release"), (Prop "ro.build.version.sdk"))
Write-Info ("  flavor   : {0}" -f (Prop "ro.build.flavor"))
Write-Info ("  指纹     : {0}" -f (Prop "ro.build.fingerprint"))
Write-Info ("  Treble   : {0}" -f (Prop "ro.treble.enabled"))
Write-Info ("  VNDK     : {0}" -f (Prop "ro.vndk.version"))
Write-Info ("  槽位     : {0}" -f (Prop "ro.boot.slot_suffix"))
Write-Info ""
Write-Info "  --- 解锁状态（可信判据，来自 TEE） ---"
Write-Info ("  ro.boot.bl_unlock                  = {0}" -f $blUn)
Write-Info ("  ro.keymaster.xxx.vbmeta_state      = {0}" -f $kbVm)
Write-Info ("  ro.keymaster.xxx.verifiedbootstate = {0}" -f $kbSt)
if ($isUnlocked) { Write-Ok "  Bootloader 已解锁（TEE 判定 orange / unlocked）" }
else { Write-Warn "  TEE 未报告解锁状态，请用 fastboot getvar unlocked 复核" }
Write-Info ""
Write-Info "  --- 不可信属性（GSI 下被魅族 bootloader 硬写，勿据此判断） ---"
Write-Info ("  ro.boot.flash.locked       = {0}" -f (Prop "ro.boot.flash.locked"))
Write-Info ("  ro.boot.verifiedbootstate  = {0}" -f (Prop "ro.boot.verifiedbootstate"))

$gms = (& $adb shell "pm list packages" 2>&1 | Out-String)
$hasPlay = $gms -match "com\.android\.vending"
$hasGms  = $gms -match "com\.google\.android\.gms"
Write-Info ""
Write-Info ("  Play商店 : {0}" -f $(if($hasPlay){"已安装 ✅"}else{"未找到 ❌"}))
Write-Info ("  GMS核心  : {0}" -f $(if($hasGms){"已安装 ✅"}else{"未找到 ❌"}))
Write-Info ("  应用总数 : {0}" -f (($gms -split "`r?`n" | Where-Object { $_ -match '^package:' }).Count))
if ($ver -match 'Pixel|Lineage|crDroid|Evolution|AOSP|gsi') { Write-Ok "系统识别正常：$ver" }
else { Write-Warn "系统名称异常：$ver" }

Write-Banner "体检完成"
Wait-Exit
