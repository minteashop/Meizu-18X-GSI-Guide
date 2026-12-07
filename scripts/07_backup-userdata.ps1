# 07_backup-userdata.ps1
# 备份 / 恢复用户数据（userdata 分区）
#
# 用途：解锁 BL 会清空全部数据。本脚本可提前把内部存储导出为 tar 归档。
# 限制：不备份 /data/media 以外的系统缓存；APK 私钥（/data/misc）加密内容
#       换机后可能无法解密，但用户文件本身没问题。
#
# 用法：
#   07_backup-userdata.ps1                 # 备份到 %LOCALAPPDATA%\Meizu18X\backup\<时间戳>
#   07_backup-userdata.ps1 -Restore <归档> # 从归档恢复
#   07_backup-userdata.ps1 -List           # 列出备份

param(
    [string]$Restore = "",
    [switch]$List
)

$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot "lib\common.ps1")
Initialize-Workspace

$BackupDir = Join-Path $script:WorkDir "backup"
New-Item -ItemType Directory -Force -Path $BackupDir | Out-Null

$adb = Get-AdbPath
if (-not $adb) { Write-Err "找不到 adb，请先运行 00_install-toolchain.cmd"; Wait-Exit; exit 1 }

function Get-Serials {
    $out = & $adb devices 2>&1 | Out-String
    $r = @()
    foreach ($line in ($out -split "`r?`n")) {
        if ($line -match '^(\S+)\s+device$') { $r += $Matches[1] }
    }
    return $r
}

# ---------------------------------------------------------------- 列表
if ($List) {
    Write-Banner "已有备份"
    $items = @(Get-ChildItem $BackupDir -File -EA SilentlyContinue | Sort-Object LastWriteTime -Descending)
    if ($items.Count -eq 0) { Write-Warn "备份目录为空: $BackupDir" }
    else {
        foreach ($i in $items) {
            Write-Info ("  {0,-45} {1,10:N1} MB   {2}" -f $i.Name, ($i.Length/1MB), $i.LastWriteTime.ToString("yyyy-MM-dd HH:mm"))
        }
    }
    Wait-Exit; exit 0
}

$ser = Get-Serials
if ($ser.Count -eq 0) {
    Write-Err "没有已授权的 adb 设备"
    Write-Info "手机需已开机、已开启『开发者选项 -> USB 调试』并已授权本电脑。"
    Wait-Exit; exit 1
}
Write-Ok "设备: $($ser -join ', ')"

# ---------------------------------------------------------------- 恢复
if ($Restore) {
    if (-not (Test-Path $Restore)) { Write-Err "归档不存在: $Restore"; Wait-Exit; exit 2 }
    Write-Step "恢复归档到 /data"
    Write-Warn "这会覆盖当前 /data 内容。"
    Write-Info "推送中（大文件请等待）..."
    & $adb push $Restore /data/local/tmp/restore.tar 2>&1 | Out-Null
    Write-Info "解包中 ..."
    $r = & $adb shell "tar xf /data/local/tmp/restore.tar -C /data" 2>&1 | Out-String
    if ($r -match '(?i)error|denied') { Write-Warn "解包输出: $($r.Trim())" }
    & $adb shell "rm -f /data/local/tmp/restore.tar" 2>&1 | Out-Null
    Write-Ok "恢复完成，建议重启: adb reboot"
    Wait-Exit; exit 0
}

# ---------------------------------------------------------------- 备份
Write-Step "导出 /data 为归档"
$stamp = Get-Date -Format "yyyyMMdd-HHmmss"
$out = Join-Path $BackupDir "data-$stamp.tar"

Write-Info "在设备上打包 /data （需要 root；GSI 下 adb root 通常可用）..."
$rootTry = & $adb root 2>&1 | Out-String
if ($rootTry -notmatch '(?i)restarting|as root|adbd is already running as root') {
    Write-Warn "无法取得 root，改用普通用户权限导出（部分目录会跳过）"
}

Write-Info "打包中，请勿拔线 ..."
$sw = [Diagnostics.Stopwatch]::StartNew()
& $adb shell "cd / && tar cf /data/local/tmp/data.tar --exclude=local/tmp . 2>/dev/null; echo DONE" 2>&1 | Out-String | Out-Null
$sw.Stop()

Write-Info "拉取到本机 ..."
$pull = & $adb pull /data/local/tmp/data.tar $out 2>&1 | Out-String
if (-not (Test-Path $out)) {
    Write-Err "拉取失败"
    ($pull -split "`r?`n" | Where-Object { $_ }) | Select-Object -Last 5 | ForEach-Object { Write-Info "  $_" }
    Wait-Exit; exit 3
}
& $adb shell "rm -f /data/local/tmp/data.tar" 2>&1 | Out-Null

$len = (Get-Item $out).Length
Write-Ok "备份完成"
Write-Info ("  文件 : {0}" -f $out)
Write-Info ("  大小 : {0:N1} MB   用时 {1:N0} 秒" -f ($len/1MB), $sw.Elapsed.TotalSeconds)
Write-Host ""
Write-Host "  ⚠️ 务必把该文件另存一份到电脑/网盘 —— 解锁会清空手机。 " -ForegroundColor Yellow
Write-Host ""
Wait-Exit
