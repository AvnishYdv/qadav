$ErrorActionPreference = "Stop"
$rootDir = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
Set-Location $rootDir

$qyn = Join-Path $rootDir "bin\qyn_native.exe"
$tmpDir = Join-Path $rootDir "TMP\p14_cluster"
if (Test-Path $tmpDir) { Remove-Item $tmpDir -Recurse -Force }
New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null

$wExe = Join-Path $tmpDir "p14_worker.exe"
$cExe = Join-Path $tmpDir "p14_coord.exe"

& $qyn "examples\p14_cluster_worker.ydv" -o $wExe
if ($LASTEXITCODE -ne 0) { throw "worker compile failed: $LASTEXITCODE" }
& $qyn "examples\p14_cluster_coord.ydv" -o $cExe
if ($LASTEXITCODE -ne 0) { throw "coord compile failed: $LASTEXITCODE" }

$sw = [System.Diagnostics.Stopwatch]::StartNew()
$out = & $cExe
$rc = $LASTEXITCODE
$sw.Stop()

Write-Output ("$($out -join '') exit=$rc totalMs=$($sw.ElapsedMilliseconds)")
Remove-Item $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
if ($rc -ne 0) { exit 1 }
exit 0
