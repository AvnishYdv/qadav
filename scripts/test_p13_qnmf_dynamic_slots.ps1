$ErrorActionPreference = "Stop"
$rootDir = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
Set-Location $rootDir

$qyn = Join-Path $rootDir "bin\qyn_native.exe"
$tmpDir = Join-Path $rootDir "TMP\p13_qnmf"
if (Test-Path $tmpDir) { Remove-Item $tmpDir -Recurse -Force }
New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null

$exe = Join-Path $tmpDir "qnmf_p13.exe"
& $qyn "examples\qnmf_p13_dynamic_slots.ydv" -o $exe
if ($LASTEXITCODE -ne 0) { throw "compile failed: $LASTEXITCODE" }

$sw = [System.Diagnostics.Stopwatch]::StartNew()
$out = & $exe
$rc = $LASTEXITCODE
$sw.Stop()

($out -join "") -split "(?=EXP |CONT_ABC )" | ForEach-Object { Write-Output $_ }
Write-Output ("qnmf_p13 exit=$rc elapsedMs=$($sw.ElapsedMilliseconds)")
Remove-Item $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
if ($rc -ne 0) { exit 1 }
exit 0
