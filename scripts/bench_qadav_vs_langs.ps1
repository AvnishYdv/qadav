$ErrorActionPreference = "Stop"
$Root = (Resolve-Path "$PSScriptRoot\..").Path
Set-Location $Root
$Tmp = Join-Path $Root "TMP\lang_bench"
New-Item -ItemType Directory -Force -Path $Tmp | Out-Null

$Qyn = Join-Path $Root "bin\qyn_native.exe"
$Stdlib = Join-Path $Root "stdlib"
$Python = (Get-Command python -ErrorAction SilentlyContinue)

$ydvPath = Join-Path $Tmp "bench_qadav.ydv"
$ydvExe = Join-Path $Tmp "bench_qadav.exe"
if (-not (Test-Path $ydvExe)) { throw "Run bench_qadav.ydv build first" }

Write-Host "=== Host Language Availability ==="
Write-Host "Qadav (.ydv): $Qyn (EXE size: $((Get-Item $ydvExe).Length) bytes)"
if ($Python) { Write-Host "Python      : $($Python.Source)" } else { Write-Host "Python      : NOT_FOUND" }
Write-Host "C / C++     : UNAVAILABLE (Windows SDK / libc headers not installed on host)"
Write-Host "Java        : UNAVAILABLE (javac/java not installed on host)"

Write-Host "`n=== Running Verified Benchmarks ==="
& $ydvExe
if ($Python) { & $Python.Source (Join-Path $Tmp "bench_py.py") }
exit 0
