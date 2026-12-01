$ErrorActionPreference = "Stop"
$rootDir = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
Set-Location $rootDir

$qyn = Join-Path $rootDir "bin\qyn_native.exe"
$tmpDir = Join-Path $rootDir "TMP\p14_qnmf"
if (Test-Path $tmpDir) { Remove-Item $tmpDir -Recurse -Force }
New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null

$exe = Join-Path $tmpDir "qnmf_p14.exe"
& $qyn "examples\qnmf_p14_reasoning_split_merge.ydv" -o $exe
if ($LASTEXITCODE -ne 0) { throw "compile failed: $LASTEXITCODE" }

$sw = [System.Diagnostics.Stopwatch]::StartNew()
$out = & $exe
$rc = $LASTEXITCODE
$sw.Stop()

($out -join "") -split "(?=D64_SPLIT |REASON )" | ForEach-Object { Write-Output $_ }
Write-Output ("qnmf_p14 exit=$rc elapsedMs=$($sw.ElapsedMilliseconds)")
Remove-Item $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
if ($rc -ne 0) { exit 1 }
exit 0
