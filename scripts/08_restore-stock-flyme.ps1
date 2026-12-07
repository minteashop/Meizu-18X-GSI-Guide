# 08_restore-stock-flyme.ps1
# 回退到官方 Flyme（两种方式）
#
#   方式 A（快，推荐）: fastboot 线刷原厂 system + 擦数据
#       需要原厂 system.img（从 super_*.img 里拆出）
#   方式 B（救砖）  : 9008 EDL + QFIL 全量线刷原厂包
#       BL 锁死也能救，但需要完整原厂固件 + 手动 GUI 操作
#
# 用法：
#   08_restore-stock-flyme.ps1 -Method A
#   08_restore-stock-flyme.ps1 -Method B
#   08_restore-stock-flyme.ps1 -Method A -Image <原厂 system.img>

param(
    [ValidateSet("A","B","")][string]$Method = "",
    [string]$Image = "",
    [switch]$Force
)

$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot "lib\common.ps1")
Initialize-Workspace

$adb = Get-AdbPath
$fb  = Get-FastbootPath
$qpstBin = Get-QpstBinPath

Write-Banner "回退到官方 Flyme"

if (-not $Method) {
    Write-Info "请选择回退方式："
    Write-Info ""
    Write-Host "  A) fastboot 线刷原厂 system  (快，需要原厂 system.img，BL 需已解锁)" -ForegroundColor Cyan
    Write-Host "  B) 9008 EDL 全量线刷原厂包   (慢/繁琐，BL 锁死也能救)" -ForegroundColor Cyan
    Write-Info ""
    $Method = (Read-Host "输入 A 或 B").Trim().ToUpper()
    if ($Method -notin @("A","B")) { Write-Err "无效选择"; Wait-Exit; exit 1 }
}

# ================================================================ 方式 A
if ($Method -eq "A") {
    Write-Step "方式 A：fastboot 线刷原厂 system"

    if (-not $Image) {
        $cands = @(
            (Join-Path $script:FirmwareDir "system_stock.img"),
            (Join-Path $script:FirmwareDir "system.img")
        )
        foreach ($c in $cands) { if (Test-Path $c) { $Image = $c; break } }
    }
    if (-not $Image -or -not (Test-Path $Image)) {
        Write-Err "未找到原厂 system.img"
        Write-Info "原厂固件包里的 system 在 super_1..6.img 中，需先用 payload/extract 工具拆出。"
        Write-Info "也可用 '-Image <路径>' 手动指定。"
        Wait-Exit; exit 1
    }
    if ($Image -match '[^\x00-\x7F]') {
        Write-Warn "镜像路径含中文，fastboot 会失败 —— 请复制到纯 ASCII 路径后再运行。"
        Wait-Exit; exit 1
    }

    Write-Ok "镜像: $Image  ($([math]::Round((Get-Item $Image).Length/1MB,1)) MB)"

    Stop-AdbServer
    $ser = Get-AndroidDeviceSerial
    if ($ser) {
        Write-Info "adb reboot fastboot ..."
        & $adb reboot fastboot 2>&1 | Out-Null
        Start-Sleep -Seconds 15
    } else { Write-Info "等待 fastboot 设备 ..." }
    Stop-AdbServer

    $fbSer = Wait-ForDevice -Kind fastboot -TimeoutSec 60
    if (-not $fbSer) {
        Write-Err "未检测到 fastboot 设备"
        Write-Info "若手机停在 bootloader 界面而电脑看不到 -> 运行 04_install-fastboot-driver.cmd"
        Wait-Exit; exit 2
    }
    Write-Ok "fastboot: $fbSer"

    # 原厂 system 需要 product / system_ext 空间，先确认
    Write-Step "检查分区空间"
    $all = Invoke-Native $fb @("getvar","all")
    ($all -split "`r?`n" | Where-Object { $_ -match 'partition-size:(system|product|system_ext)_a:' }) |
        ForEach-Object { Write-Info ("  " + ($_ -replace '\s+',' ').Trim()) }

    Write-Step "刷入原厂 system"
    $out = Invoke-Native $fb @("flash","system",$Image) -TimeoutSec 1800
    ($out -split "`r?`n" | Where-Object { $_ -match '(?i)OKAY|FAILED' }) | Select-Object -Last 4 | ForEach-Object { Write-Info "  $_" }
    if ($out -notmatch '(?i)OKAY') { Write-Err "刷入失败"; Wait-Exit; exit 3 }
    Write-Ok "system 写入成功"

    Write-Step "擦除数据并回刷原厂 vbmeta"
    $w = Invoke-Native $fb @("-w") -TimeoutSec 600
    ($w -split "`r?`n" | Where-Object { $_ -match '(?i)Erasing|OKAY' }) | Select-Object -Last 4 | ForEach-Object { Write-Info "  $_" }

    $stockVbm = Join-Path $script:FirmwareDir "vbmeta.img"
    if (Test-Path $stockVbm) {
        foreach ($v in @("vbmeta_a","vbmeta_b")) {
            Invoke-Native $fb @("flash",$v,$stockVbm) | Out-Null
        }
        Write-Ok "已回刷原厂 vbmeta（恢复 AVB 校验）"
    } else {
        Write-Warn "未找到原厂 vbmeta.img，AVB 校验仍处于关闭状态（不影响启动，但系统会显示『已解锁』）"
    }

    Invoke-Native $fb @("reboot") | Out-Null
    Write-Info "等待 60 秒开机 ..."
    Start-Sleep -Seconds 60
    Write-Ok "已回退到官方 Flyme"
    Wait-Exit; exit 0
}

# ================================================================ 方式 B
if ($Method -eq "B") {
    Write-Step "方式 B：9008 EDL 全量线刷"

    if (-not $qpstBin) { Write-Err "找不到 QPST (fh_loader.exe)"; Wait-Exit; exit 1 }
    $progElf = Join-Path $script:FirmwareDir "prog_firehose_ddr.elf"
    if (-not (Test-Path $progElf)) {
        Write-Err "缺少 firehose programmer: $progElf"
        Write-Info "见 firmware/README.md"
        Wait-Exit; exit 1
    }

    $ser = Get-AndroidDeviceSerial
    if ($ser) {
        Write-Info "adb reboot edl ..."
        & $adb reboot edl 2>&1 | Out-Null
        Start-Sleep -Seconds 15
    } else {
        Write-Info "请手动进 EDL：关机后按住 音量+ 和 音量- 不松手，插入数据线，屏幕全黑即成功"
        Start-Sleep -Seconds 10
    }

    $edl = $false
    for ($i=0; $i -lt 20; $i++) {
        if (Get-PnpDevice -PresentOnly -EA SilentlyContinue | Where-Object { $_.InstanceId -match 'VID_05C6&PID_9008' }) { $edl = $true; break }
        Start-Sleep -Seconds 2
    }
    if (-not $edl) { Write-Err "未检测到 9008 设备"; Wait-Exit; exit 2 }
    Write-Ok "9008 EDL 已就绪"

    Write-Info "加载 firehose programmer ..."
    $sahara = Join-Path $qpstBin "QSaharaServer.exe"
    $o = Invoke-Native $sahara @("-p","\\.\COM6","-s","13:$progElf")
    if ($o -notmatch '(?i)Sahara protocol completed') {
        Write-Err "Sahara 上传失败"
        Wait-Exit; exit 3
    }
    Write-Ok "programmer 已加载"

    Write-Banner "剩余步骤需 QFIL GUI 手动完成"
    Write-Host ""
    Write-Host "  1) 打开 QFIL（QPST\bin\QFIL.exe）" -ForegroundColor Cyan
    Write-Host "  2) 选 RawProgram 模式（Load RawProgram）" -ForegroundColor Cyan
    Write-Host "  3) 载入原厂包的 rawprogram0_unsparse.xml + patch0.xml" -ForegroundColor Cyan
    Write-Host "  4) 载入全部 super_*.img 与分区镜像" -ForegroundColor Cyan
    Write-Host "  5) 点 Start / Download，等待完成" -ForegroundColor Cyan
    Write-Host ""
    Write-Info "原厂包下载指引见 firmware/README.md"
    Write-Host ""
    Wait-Exit; exit 0
}
