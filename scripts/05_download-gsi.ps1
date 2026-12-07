# 05_download-gsi.ps1
# 多线程分段下载器（GitHub Release 直链常被限速到 ~120KB/s）
# 原理：把文件切成 N 段，每段一个独立 Range 请求，并行下载后拼接。
#
# 用法：
#   05_download-gsi.ps1
#   05_download-gsi.ps1 -Url "https://..." -Name "system.img.xz" -Connections 10

param(
    [string]$Url  = "https://github.com/Doze-off/PixelOS_GSI_treble/releases/download/2026-06-28/PixelOS-16.2-GSI_treble_arm64-ab-20260628.img.xz",
    [string]$Name = "PixelOS-16.2-GSI_treble_arm64-ab-20260628.img.xz",
    [int]$Connections = 10,
    [int]$MaxRounds = 80,
    [int]$RoundSeconds = 900
)

$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot "lib\common.ps1")
Initialize-Workspace

$UA = "Mozilla/5.0 (Windows NT 10.0; Win64; x64) Chrome/126.0 Safari/537.36"
$Out = Join-Path $script:GsiDir $Name

Write-Banner "多线程分段下载"
Write-Info "URL : $Url"
Write-Info "输出: $Out"

# ---- 总长度 ----
$head = & curl.exe --http1.1 -sS -I -L --max-time 60 -H ("User-Agent: " + $UA) $Url 2>&1 | Out-String
$len = 0
foreach ($line in ($head -split "`r?`n")) {
    if ($line -match '(?i)^content-length:\s*(\d+)') { $len = [int64]$Matches[1] }
}
if ($len -le 0) { Write-Err "无法获取文件长度（可能被反爬或需要登录）"; Wait-Exit; exit 1 }
Write-Ok ("大小: {0} bytes ({1} GB)" -f $len, [math]::Round($len/1GB,2))

# ---- 切段 ----
$chunk = [math]::Ceiling($len / $Connections)
$partDir = Join-Path $script:GsiDir ("_parts_" + [IO.Path]::GetFileNameWithoutExtension($Name))
$tmpDir  = Join-Path $script:GsiDir ("_tmp_"  + [IO.Path]::GetFileNameWithoutExtension($Name))
New-Item -ItemType Directory -Force -Path $partDir,$tmpDir | Out-Null

$parts = @()
for ($i=0; $i -lt $Connections; $i++) {
    $s = $i * $chunk
    $e = [math]::Min($s + $chunk - 1, $len - 1)
    if ($s -ge $len) { break }
    $parts += [pscustomobject]@{
        Idx=$i; Start=$s; End=$e; Size=($e-$s+1)
        File=(Join-Path $partDir ("p{0:D2}.bin" -f $i))
        Tmp =(Join-Path $tmpDir  ("t{0:D2}.bin" -f $i))
    }
}
Write-Ok "$($parts.Count) 段，每段约 $([math]::Round($chunk/1MB,1)) MB"

# ---- 多轮续传 ----
$round = 0
while ($true) {
    $round++
    if ($round -gt $MaxRounds) { Write-Err "超过最大轮次"; break }
    $pending = @($parts | Where-Object { -not (Test-Path $_.File) -or (Get-Item $_.File).Length -ne $_.Size })
    if ($pending.Count -eq 0) { break }

    $procs = @()
    foreach ($p in $pending) {
        Remove-Item $p.Tmp -Force -ErrorAction SilentlyContinue
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = "curl.exe"
        $psi.Arguments = "--http1.1 -sS -L --max-time $RoundSeconds " +
                        "-H `"User-Agent: $UA`" " +
                        "-r `"$($p.Start)-$($p.End)`" -o `"$($p.Tmp)`" `"$Url`""
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow  = $true
        $psi.RedirectStandardError = $false
        $psi.RedirectStandardOutput = $false
        $procs += [pscustomobject]@{ Proc=[System.Diagnostics.Process]::Start($psi); Part=$p }
    }
    Write-Info ("[{0}] 第 {1} 轮：{2} 连接，待完成 {3} 段" -f (Get-Date -Format 'HH:mm:ss'), $round, $procs.Count, $pending.Count)
    foreach ($x in $procs) { $x.Proc.WaitForExit() }

    foreach ($x in $procs) {
        $p = $x.Part
        if (-not (Test-Path $p.Tmp)) { continue }
        $tl = (Get-Item $p.Tmp).Length
        if ($tl -le 0) { continue }
        $fs = [System.IO.File]::Open($p.File, [System.IO.FileMode]::Append, [System.IO.FileAccess]::Write)
        $in = [System.IO.File]::OpenRead($p.Tmp); $in.CopyTo($fs); $in.Close(); $fs.Close()
    }
    Remove-Item (Join-Path $tmpDir "*") -Force -ErrorAction SilentlyContinue

    $done = 0; $got = 0
    foreach ($p in $parts) {
        if (Test-Path $p.File) { $l = (Get-Item $p.File).Length; $got += $l; if ($l -eq $p.Size) { $done++ } }
    }
    Write-Info ("[{0}] 完成 {1}/{2} 段，累计 {3} MB / {4} MB" -f (Get-Date -Format 'HH:mm:ss'), $done, $parts.Count, [math]::Round($got/1MB,1), [math]::Round($len/1MB,1))
}

# ---- 合并 ----
$missing = @($parts | Where-Object { -not (Test-Path $_.File) -or (Get-Item $_.File).Length -ne $_.Size })
if ($missing.Count -gt 0) { Write-Err "$($missing.Count) 段不完整，未合并"; Wait-Exit; exit 2 }
$fs = [System.IO.File]::Create($Out)
foreach ($p in $parts) { $in = [System.IO.File]::OpenRead($p.File); $in.CopyTo($fs); $in.Close() }
$fs.Close()
Remove-Item $partDir,$tmpDir -Recurse -Force -ErrorAction SilentlyContinue

$final = (Get-Item $Out).Length
if ($final -ne $len) { Write-Err "大小不一致 ($final vs $len)"; Wait-Exit; exit 3 }
Write-Ok "下载完成: $Out"
Write-Ok "SHA256: $((Get-FileHash $Out -Algorithm SHA256).Hash)"
Write-Banner "完成"
Wait-Exit
