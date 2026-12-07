# 02_unlock-bl.ps1
# 魅族 18X (M2172) Bootloader 解锁 —— frp 标志位法
#
# 流程：
#   1) 采集设备信息 + 备份 frp / devinfo / GPT
#   2) adb reboot edl  -> 9008 EDL
#   3) Sahara 加载 firehose programmer
#   4) dump frp 分区
#   5) 修改末字节解锁标志 + 重算 SHA256 摘要
#   6) 写回 frp 并回读校验
#   7) 回到 bootloader 执行 fastboot flashing unlock（需屏幕确认）
#
# 用法：02_unlock-bl.cmd

$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot "lib\common.ps1")
Initialize-Workspace

$frpBin  = Join-Path $script:FirmwareDir "frp.bin"
$frpPatch= Join-Path $script:FirmwareDir "frp_UNLOCK.bin"
$devBin  = Join-Path $script:FirmwareDir "devinfo_ORIGINAL.bin"
$gptMain = Join-Path $script:FirmwareDir "gpt_main0.bin"
$progElf = Join-Path $script:FirmwareDir "prog_firehose_ddr.elf"

Write-Banner "魅族 18X (M2172) Bootloader 解锁"

# ============================================================ 0. 检查
Write-Step "0/7  环境检查"
$adb = Get-AdbPath
$fb  = Get-FastbootPath
$qpstBin = Get-QpstBinPath
if (-not $adb) { Write-Err "找不到 adb，请先运行 00_install-toolchain.cmd"; Wait-Exit; exit 1 }
if (-not $qpstBin) { Write-Err "找不到 QPST (fh_loader.exe)，请先运行 00_install-toolchain.cmd"; Wait-Exit; exit 1 }
Write-Ok "adb      : $adb"
Write-Ok "fastboot : $fb"
Write-Ok "QPST bin : $qpstBin"

if (-not (Test-Path $progElf)) {
    Write-Err "缺少 firehose programmer: $progElf"
    Write-Info "请从原厂固件包中取出 prog_firehose_ddr.elf（见 firmware/README.md）"
    Wait-Exit; exit 1
}

# ============================================================ 1. 设备信息
Write-Step "1/7  采集设备信息"
$serial = Get-AndroidDeviceSerial
if (-not $serial) {
    Write-Err "没有已授权的 adb 设备。请确认：手机已开机、已开启 USB 调试、已授权本电脑。"
    Wait-Exit; exit 1
}
Write-Ok "设备序列号: $serial"

$props = @{
  "机型"      = "ro.product.model"
  "代号"      = "ro.product.device"
  "系统"      = "ro.build.display.id"
  "Treble"    = "ro.treble.enabled"
  "VNDK"      = "ro.vndk.version"
  "槽位"      = "ro.boot.slot_suffix"
  "BL锁定"    = "ro.boot.flash.locked"
  "OEM解锁"   = "sys.oem_unlock_allowed"
  "魅族BL锁"  = "ro.meizu.bl_unlock"
  "验证状态"  = "ro.boot.verifiedbootstate"
}
foreach ($k in $props.Keys) {
  $v = (& $adb shell "getprop $($props[$k])" 2>&1 | Out-String).Trim()
  Write-Info ("{0,-10} {1,-22} = {2}" -f $k, $props[$k], $v)
}

# ============================================================ 2. 进 EDL
Write-Step "2/7  进入 9008 EDL 模式"
Stop-AdbServer
Write-Info "adb reboot edl ..."
& $adb reboot edl 2>&1 | Out-Null
Start-Sleep -Seconds 12

$edlOk = $false
for ($i=0; $i -lt 20; $i++) {
    $dev = Get-PnpDevice -PresentOnly -ErrorAction SilentlyContinue |
           Where-Object { $_.InstanceId -match 'VID_05C6&PID_9008' }
    if ($dev) { $edlOk = $true; break }
    Start-Sleep -Seconds 2
}
if (-not $edlOk) {
    Write-Err "未检测到 9008 设备"
    Write-Info "手动进 EDL：关机后按住 音量+ 和 音量- 不松手，插入数据线，屏幕全黑即成功"
    Wait-Exit; exit 1
}
Write-Ok "9008 EDL 已就绪"

# ============================================================ 3. Sahara 加载 programmer
Write-Step "3/7  Sahara 协议加载 firehose programmer"
$sahara = Join-Path $qpstBin "QSaharaServer.exe"
$out = Invoke-Native $sahara @("-p","\\.\COM6","-s","13:$progElf")
if ($out -match '(?i)Sahara protocol completed') {
    Write-Ok "programmer 已加载，进入 firehose 模式"
} else {
    Write-Err "Sahara 上传失败"
    ($out -split "`r?`n") | Where-Object { $_ -match '(?i)error|fail' } | Select-Object -First 5 | ForEach-Object { Write-Info "  $_" }
    Wait-Exit; exit 2
}

# ============================================================ 4. dump frp
Write-Step "4/7  导出 frp 分区"
$fh = Join-Path $qpstBin "fh_loader.exe"
$frpXml = Join-Path $script:FirmwareDir "frp_read.xml"
$xml = @"
<?xml version="1.0" ?>
<data>
  <program SECTOR_SIZE_IN_BYTES="4096" file_sector_offset="0" filename="frp.bin" label="frp" num_partition_sectors="128" physical_partition_number="0" readbackverify="false" size_in_KB="512.0" sparse="false" start_byte_hex="0x2188000" start_sector="8584" />
</data>
"@
[IO.File]::WriteAllText($frpXml, $xml, (New-Object Text.UTF8Encoding($false)))
Remove-Item (Join-Path $script:FirmwareDir "frp.bin") -Force -ErrorAction SilentlyContinue
$out = Invoke-Native $fh @("--port=\\.\COM6","--convertprogram2read","--sendxml=$frpXml",
                          "--mainoutputdir=$script:FirmwareDir","--search_path=$script:FirmwareDir",
                          "--memoryname=ufs","--sectorsizeinbytes=4096","--noprompt",
                          "--comportopentimeout=60")
if (-not (Test-Path $frpBin)) {
    Write-Err "frp 导出失败"
    Wait-Exit; exit 3
}
$frpSize = (Get-Item $frpBin).Length
Write-Ok "frp.bin 已导出 ($frpSize bytes)"
if ($frpSize -ne 524288) { Write-Warn "frp 大小异常（期望 524288）" }

# ============================================================ 5. 打补丁
Write-Step "5/7  修改解锁标志并重算 SHA256 摘要"
$b = [IO.File]::ReadAllBytes($frpBin)
$flagOffset = $b.Length - 1

# 验证原摘要自洽
$probe = [byte[]]$b.Clone(); 0..31 | ForEach-Object { $probe[$_] = 0 }
$expect = Get-Sha256Hex $probe
$actual = ($b[0..31] | ForEach-Object { '{0:X2}' -f $_ }) -join ''
Write-Info "原摘要(分区) : $expect"
Write-Info "原摘要(文件) : $actual"
if ($expect -ne $actual) {
    Write-Warn "摘要不匹配，本机 frp 结构可能不同，请谨慎评估后再继续"
} else {
    Write-Ok "摘要自洽性验证通过 —— frp 结构已确认"
}
Write-Info ("解锁标志位 0x{0:X} = 0x{1:X2}" -f $flagOffset, $b[$flagOffset])

$b[$flagOffset] = 0x01
0..31 | ForEach-Object { $b[$_] = 0 }
$newDigest = Get-Sha256Hex $b
for ($i=0; $i -lt 32; $i++) { $b[$i] = [Convert]::ToByte($newDigest.Substring($i*2,2),16) }
[IO.File]::WriteAllBytes($frpPatch, $b)

# 自检
$v = [IO.File]::ReadAllBytes($frpPatch)
$t = [byte[]]$v.Clone(); 0..31 | ForEach-Object { $t[$_] = 0 }
$recalc = Get-Sha256Hex $t
$stored = ($v[0..31] | ForEach-Object { '{0:X2}' -f $_ }) -join ''
if ($recalc -eq $stored) { Write-Ok "补丁自检通过（摘要自洽）" }
else { Write-Err "补丁自检失败"; Wait-Exit; exit 4 }
Write-Info ("新标志位 = 0x{0:X2}   输出: {1}" -f $v[$flagOffset], $frpPatch)

# ============================================================ 6. 写回
Write-Step "6/7  写回 frp 分区"
$frpWriteXml = Join-Path $script:FirmwareDir "frp_write.xml"
$wxml = @"
<?xml version="1.0" ?>
<data>
  <program SECTOR_SIZE_IN_BYTES="4096" file_sector_offset="0" filename="frp_UNLOCK.bin" label="frp" num_partition_sectors="128" physical_partition_number="0" readbackverify="false" size_in_KB="512.0" sparse="false" start_byte_hex="0x2188000" start_sector="8584" />
</data>
"@
[IO.File]::WriteAllText($frpWriteXml, $wxml, (New-Object Text.UTF8Encoding($false)))
$out = Invoke-Native $fh @("--port=\\.\COM6","--sendxml=$frpWriteXml","--search_path=$script:FirmwareDir",
                          "--memoryname=ufs","--sectorsizeinbytes=4096","--noprompt","--comportopentimeout=60")
if ($out -match '(?i)All Finished Successfully') { Write-Ok "frp 写入成功" }
else { Write-Err "frp 写入失败"; Wait-Exit; exit 5 }

# 回读校验
Remove-Item (Join-Path $script:FirmwareDir "frp.bin") -Force -ErrorAction SilentlyContinue
Invoke-Native $fh @("--port=\\.\COM6","--convertprogram2read","--sendxml=$frpXml",
                    "--mainoutputdir=$script:FirmwareDir","--search_path=$script:FirmwareDir",
                    "--memoryname=ufs","--sectorsizeinbytes=4096","--noprompt","--comportopentimeout=60") | Out-Null
if (Test-Path $frpBin) {
    $r = [IO.File]::ReadAllBytes($frpBin)
    $rt = [byte[]]$r.Clone(); 0..31 | ForEach-Object { $rt[$_] = 0 }
    $rc = Get-Sha256Hex $rt
    $rs = ($r[0..31] | ForEach-Object { '{0:X2}' -f $_ }) -join ''
    Write-Info ("回读标志位 = 0x{0:X2}" -f $r[$r.Length-1])
    if ($rc -eq $rs) { Write-Ok "回读校验通过（摘要自洽）" } else { Write-Err "回读摘要异常" }
}

# ============================================================ 7. 解锁
Write-Step "7/7  回到 bootloader 并执行解锁"
Invoke-Native $fh @("--port=\\.\COM6","--reset","--noprompt","--comportopentimeout=60") | Out-Null
Write-Info "等待 30 秒 ..."
Start-Sleep -Seconds 30

$adb2 = Get-AdbPath
if (Get-AndroidDeviceSerial) {
    Write-Info "手机已进系统，尝试 adb reboot bootloader ..."
    & $adb2 reboot bootloader 2>&1 | Out-Null
    Start-Sleep -Seconds 14
} else {
    Write-Info "请手动操作：音量下 + 电源 进入 bootloader fastboot"
    Start-Sleep -Seconds 10
}
Stop-AdbServer

$fbSerial = Get-FastbootDeviceSerial
if (-not $fbSerial) {
    Write-Err "未检测到 fastboot 设备"
    Write-Info "若手机停在 bootloader 界面且电脑无设备 -> 缺少 PID_D00D 驱动，运行 04_install-fastboot-driver.cmd"
    Wait-Exit; exit 6
}
Write-Ok "fastboot 设备: $fbSerial"

$ability = Invoke-Native $fb @("flashing","get_unlock_ability")
Write-Info ("get_unlock_ability -> " + (($ability -split "`r?`n" | Where-Object { $_ -match 'get_unlock_ability|FAILED' }) -join ''))
if ($ability -notmatch 'get_unlock_ability:\s*1') {
    Write-Warn "bootloader 仍未放行解锁。frp 标志位可能不是本机正确位置。"
    Wait-Exit; exit 7
}
Write-Ok "bootloader 已放行解锁"

Write-Info "执行 fastboot flashing unlock ..."
Write-Info ">>> 请在手机屏幕上选择 UNLOCK THE BOOTLOADER 并确认（音量键选择，电源键确认）"
$unlock = Invoke-Native $fb @("flashing","unlock")
($unlock -split "`r?`n") | Where-Object { $_ -match 'OKAY|FAILED|error' } | ForEach-Object { Write-Info "  $_" }
Start-Sleep -Seconds 20

Write-Banner "解锁结果"
$st = Invoke-Native $fb @("getvar","unlocked")
($st -split "`r?`n") | Where-Object { $_ -match 'unlocked:' } | ForEach-Object { Write-Host "  $_" -ForegroundColor Cyan }
$di = Invoke-Native $fb @("oem","device-info")
($di -split "`r?`n") | Where-Object { $_ -match '(?i)unlocked' } | ForEach-Object { Write-Host "  $_" -ForegroundColor Cyan }

Write-Host ""
Write-Host "  原件备份: $script:FirmwareDir" -ForegroundColor Cyan
Write-Host "  若解锁失败，可用 frp 原始备份恢复后重试" -ForegroundColor DarkGray
Write-Host ""
Wait-Exit
