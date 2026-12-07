# Meizu-18X-GSI-Guide - shared helpers
# 所有脚本共用。注意：本文件不可直接执行。

Set-StrictMode -Version Latest

$script:RepoRoot   = Split-Path -Parent (Split-Path -Parent $PSCommandPath)
$script:WorkDir    = Join-Path $env:LOCALAPPDATA "Meizu18X"
$script:ToolsDir   = Join-Path $script:WorkDir "tools"
$script:PlatformTools = Join-Path $script:ToolsDir "platform-tools"
$script:QPSTDir    = Join-Path $script:ToolsDir "QPST"
$script:FirmwareDir = Join-Path $script:WorkDir "firmware"
$script:GsiDir     = Join-Path $script:WorkDir "gsi"
$script:LogsDir    = Join-Path $script:WorkDir "logs"

function Initialize-Workspace {
    foreach ($d in @($script:ToolsDir,$script:FirmwareDir,$script:GsiDir,$script:LogsDir)) {
        if (-not (Test-Path $d)) { New-Item -ItemType Directory -Force -Path $d | Out-Null }
    }
}

function Get-AdbPath {
    $p = Join-Path $script:PlatformTools "adb.exe"
    if (Test-Path $p) { return $p }
    $cmd = Get-Command adb -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    return $null
}

function Get-FastbootPath {
    $p = Join-Path $script:PlatformTools "fastboot.exe"
    if (Test-Path $p) { return $p }
    $cmd = Get-Command fastboot -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    return $null
}

function Get-QpstBinPath {
    $cands = @(
        (Join-Path $script:QPSTDir "bin"),
        "C:\Program Files (x86)\Qualcomm\QPST\bin",
        "C:\Program Files\Qualcomm\QPST\bin"
    )
    foreach ($c in $cands) {
        if (Test-Path (Join-Path $c "fh_loader.exe")) { return $c }
    }
    return $null
}

function Test-Administrator {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    $pr = New-Object Security.Principal.WindowsPrincipal($id)
    return $pr.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Invoke-Elevated {
    <# 重新以管理员身份运行当前脚本 #>
    param([string]$ScriptPath)
    try {
        Start-Process powershell -Verb RunAs -Wait -ArgumentList @(
            "-NoProfile", "-ExecutionPolicy", "Bypass", "-File", "`"$ScriptPath`""
        )
    } catch {
        Write-Host "[!] 提权失败: $($_.Exception.Message)" -ForegroundColor Red
    }
}

function Write-Banner {
    param([string]$Text)
    Write-Host ""
    Write-Host ("=" * 68) -ForegroundColor Cyan
    Write-Host "  $Text" -ForegroundColor Cyan
    Write-Host ("=" * 68) -ForegroundColor Cyan
}

function Write-Step {
    param([string]$Text)
    Write-Host ""
    Write-Host ">>> $Text" -ForegroundColor Yellow
}

function Write-Ok    { param([string]$t) Write-Host "  [OK] $t" -ForegroundColor Green }
function Write-Info  { param([string]$t) Write-Host "  $t" }
function Write-Warn  { param([string]$t) Write-Host "  [!] $t" -ForegroundColor Yellow }
function Write-Err   { param([string]$t) Write-Host "  [X] $t" -ForegroundColor Red }

function Get-AndroidDeviceSerial {
    <# 返回当前已授权的设备序列号，没有则返回空 #>
    $adb = Get-AdbPath
    if (-not $adb) { return "" }
    $out = & $adb devices 2>&1 | Out-String
    foreach ($line in ($out -split "`r?`n")) {
        if ($line -match '^(\S+)\s+device$') { return $Matches[1] }
    }
    return ""
}

function Get-FastbootDeviceSerial {
    $fb = Get-FastbootPath
    if (-not $fb) { return "" }
    $out = & $fb devices 2>&1 | Out-String
    foreach ($line in ($out -split "`r?`n")) {
        if ($line -match '^(\S+)\s+fastboot') { return $Matches[1] }
    }
    return ""
}

function Invoke-Native {
    <# 执行原生程序并返回完整输出文本 #>
    param(
        [Parameter(Mandatory=$true)][string]$FilePath,
        [string[]]$Arguments = @(),
        [int]$TimeoutSec = 0
    )
    $out = ""
    if ($TimeoutSec -gt 0) {
        $job = Start-Job -ScriptBlock {
            param($fp,$ar)
            & $fp @ar 2>&1 | Out-String
        } -ArgumentList $FilePath, $Arguments
        if (Wait-Job $job -Timeout $TimeoutSec) { $out = Receive-Job $job }
        else { Stop-Job $job; $out = "[TIMEOUT after ${TimeoutSec}s]" }
        Remove-Job $job -Force -ErrorAction SilentlyContinue
    } else {
        $out = & $FilePath @Arguments 2>&1 | Out-String
    }
    return $out
}

function Wait-ForDevice {
    <# 等待 adb / fastboot 设备出现，带超时 #>
    param(
        [ValidateSet("adb","fastboot")][string]$Kind = "adb",
        [int]$TimeoutSec = 60
    )
    $elapsed = 0
    while ($elapsed -lt $TimeoutSec) {
        $serial = if ($Kind -eq "adb") { Get-AndroidDeviceSerial } else { Get-FastbootDeviceSerial }
        if ($serial) { return $serial }
        Start-Sleep -Seconds 2
        $elapsed += 2
    }
    return ""
}

function Stop-AdbServer {
    <# fastbootd 基于 ADB 协议实现，adb server 占用会抢接口 #>
    $adb = Get-AdbPath
    if ($adb) { & $adb kill-server 2>&1 | Out-Null }
    Get-Process adb -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 1
}

function Get-PartitionTable {
    <# 解析 GPT 主表，返回分区名 / 起始扇区 / 扇区数 #>
    param([string]$GptFile)
    if (-not (Test-Path $GptFile)) { return @() }
    $b = [IO.File]::ReadAllBytes($GptFile)
    $out = @()
    for ($i=0; $i -lt 32; $i++) {
        $e = 0x2000 + $i*128
        if ($e + 128 -gt $b.Length) { break }
        $first = [BitConverter]::ToInt64($b, $e+32)
        $last  = [BitConverter]::ToInt64($b, $e+40)
        $name  = ([Text.Encoding]::Unicode.GetString($b, $e+56, 72)).Trim([char]0)
        if ([string]::IsNullOrWhiteSpace($name)) { continue }
        $out += [pscustomobject]@{ Name=$name; Start=$first; Sectors=($last-$first+1) }
    }
    return $out
}

function Get-Sha256Hex {
    param([byte[]]$Data)
    $sha = [Security.Cryptography.SHA256]::Create()
    $h = $sha.ComputeHash($Data); $sha.Dispose()
    return (($h | ForEach-Object { '{0:X2}' -f $_ }) -join '')
}

function Get-FileSha256 {
    param([string]$Path)
    return (Get-FileHash $Path -Algorithm SHA256).Hash
}
function Wait-Exit {
    <# 结束时暂停。非交互（stdin 被重定向）时自动跳过，避免自动化环境挂死。 #>
    param([string]$Text = "按 Enter 退出")
    $redirected = $true
    try { $redirected = [Console]::IsInputRedirected } catch { $redirected = $true }
    if ($redirected) { return }
    try { [void](Read-Host $Text) } catch { }
}

function Get-Count {
    <# 安全的数组计数：StrictMode 下标量 .Count 会抛错；$null 必须算 0 #>
    param($InputObject)
    if ($null -eq $InputObject) { return 0 }
    return @($InputObject).Count
}