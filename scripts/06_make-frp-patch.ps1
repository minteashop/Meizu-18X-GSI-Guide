# 06_make-frp-patch.ps1
# 独立工具：读取 frp 分区备份，生成解锁补丁 (frp_UNLOCK.bin)
#
# frp 分区结构（魅族 18X 实测）：
#   0x00000-0x0001F  SHA256 摘要（对整个分区计算，摘要字段本身置 0）
#   ...
#   0x7FFFF (末字节)  解锁标志：0x00 = 锁定，0x01 = 已解锁
#
# 用法：06_make-frp-patch.ps1 [-In <frp.bin>] [-Out <frp_UNLOCK.bin>] [-Offset <字节偏移>]

param(
    [string]$In  = "",
    [string]$Out = "",
    [int]$Offset  = -1,      # -1 = 自动使用最后一个字节
    [switch]$VerifyOnly
)

$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot "lib\common.ps1")
Initialize-Workspace

Write-Banner "生成 frp 解锁补丁"

if (-not $In) {
    $In = Join-Path $script:FirmwareDir "frp.bin"
    if (-not (Test-Path $In)) {
        Write-Err "找不到 frp 备份: $In"
        Write-Info "请先用 02_unlock-bl.ps1 的第 4 步导出 frp，或从备份目录复制 frp.bin"
        Wait-Exit; exit 1
    }
}
if (-not (Test-Path $In)) { Write-Err "输入文件不存在: $In"; Wait-Exit; exit 1 }
if (-not $Out) { $Out = Join-Path $script:FirmwareDir "frp_UNLOCK.bin" }

$b = [IO.File]::ReadAllBytes($In)
Write-Info "输入 : $In  ($($b.Length) bytes)"

# ---- 摘要自洽性验证 ----
Write-Step "1/3  摘要自洽性验证"
$probe = [byte[]]$b.Clone(); 0..31 | ForEach-Object { $probe[$_] = 0 }
$expect = Get-Sha256Hex $probe
$actual = ($b[0..31] | ForEach-Object { '{0:X2}' -f $_ }) -join ''
Write-Info "计算值 : $expect"
Write-Info "文件值 : $actual"
if ($expect -eq $actual) { Write-Ok "摘要自洽 —— 确认此为标准 frp 结构" }
else {
    Write-Warn "摘要不匹配，该 frp 可能不是标准结构，补丁可能无效"
}

# ---- 定位标志位 ----
Write-Step "2/3  定位解锁标志位"
if ($Offset -lt 0) { $Offset = $b.Length - 1 }
Write-Info ("候选偏移 0x{0:X}  当前值 0x{1:X2}" -f $Offset, $b[$Offset])
$cands = @()
for ($i = 0x7FF00; $i -le 0x7FFFF; $i++) { if ($b[$i] -eq 0x0F) { $cands += $i } }
if ($cands.Count -gt 0) {
    Write-Info ("末 4KB 内 0x0F 候选: " + (($cands | ForEach-Object { '0x{0:X}' -f $_ }) -join ', '))
}
if ($VerifyOnly) { Write-Banner "仅验证模式完成"; Wait-Exit; exit 0 }

# ---- 生成补丁 ----
Write-Step "3/3  生成补丁"
$c = [byte[]]$b.Clone()
$c[$Offset] = 0x01
0..31 | ForEach-Object { $c[$_] = 0 }
$digest = Get-Sha256Hex $c
for ($i=0; $i -lt 32; $i++) { $c[$i] = [Convert]::ToByte($digest.Substring($i*2,2),16) }
[IO.File]::WriteAllBytes($Out, $c)
Write-Ok "输出 : $Out"

# 自检
$v = [IO.File]::ReadAllBytes($Out)
$t = [byte[]]$v.Clone(); 0..31 | ForEach-Object { $t[$_] = 0 }
$re = Get-Sha256Hex $t
$st = ($v[0..31] | ForEach-Object { '{0:X2}' -f $_ }) -join ''
if ($re -eq $st) { Write-Ok "补丁自检通过（摘要自洽）" } else { Write-Err "补丁自检失败"; exit 2 }

Write-Info ("新摘要 : {0}" -f $st)
Write-Info ("新标志 : 0x{0:X2} @ 0x{1:X}" -f $v[$Offset], $Offset)
Write-Info ("差异字节数 : {0}" -f (Get-Count (0..($b.Length-1) | Where-Object { $b[$_] -ne $v[$_] })))
Write-Banner "补丁生成完成"
Wait-Exit
