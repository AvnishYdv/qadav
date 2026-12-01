$ErrorActionPreference = "Stop"
$rootDir = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
Set-Location $rootDir

$tmpDir = Join-Path $rootDir "TMP\p13_boot"
if (Test-Path $tmpDir) { Remove-Item $tmpDir -Recurse -Force }
New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null

$srcFile = Join-Path $rootDir "compiler\qyn_native.ydv"
$s0 = Join-Path $rootDir "bin\qyn_native.exe"
$s1 = Join-Path $tmpDir "stage1.exe"
$s2 = Join-Path $tmpDir "stage2.exe"
$s3 = Join-Path $tmpDir "stage3.exe"
$s4 = Join-Path $tmpDir "stage4.exe"

$srcHash = (Get-FileHash $srcFile -Algorithm SHA256).Hash
$h0 = (Get-FileHash $s0 -Algorithm SHA256).Hash
Write-Host ("Source: {0} ({1} B)" -f $srcHash, (Get-Item $srcFile).Length)
Write-Host ("Stage0: {0} ({1} B)" -f $h0, (Get-Item $s0).Length)

$stages = @(
    @{ Name = "Stage1"; Compiler = $s0; Out = $s1 },
    @{ Name = "Stage2"; Compiler = $s1; Out = $s2 },
    @{ Name = "Stage3"; Compiler = $s2; Out = $s3 },
    @{ Name = "Stage4"; Compiler = $s3; Out = $s4 }
)

foreach ($st in $stages) {
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    & $st.Compiler $srcFile -o $st.Out
    $rc = $LASTEXITCODE
    $sw.Stop()
    if ($rc -ne 0) { throw "$($st.Name) failed with exit=$rc" }
    $h = (Get-FileHash $st.Out -Algorithm SHA256).Hash
    $sz = (Get-Item $st.Out).Length
    Write-Host ("{0}: {1} ({2} B, {3} ms, exit={4})" -f $st.Name, $h, $sz, $sw.ElapsedMilliseconds, $rc)
}

$h1 = (Get-FileHash $s1 -Algorithm SHA256).Hash
$h2 = (Get-FileHash $s2 -Algorithm SHA256).Hash
$h3 = (Get-FileHash $s3 -Algorithm SHA256).Hash
$h4 = (Get-FileHash $s4 -Algorithm SHA256).Hash

$match34 = ($h3 -eq $h4)
$match04 = ($h0 -eq $h4)
Write-Host ("Stage3==Stage4: {0} | Stage0==Stage4: {1}" -f $match34, $match04)

Remove-Item $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
if (-not $match34) { exit 1 }
exit 0
