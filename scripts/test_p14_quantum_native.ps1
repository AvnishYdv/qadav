$ErrorActionPreference = "Stop"
$rootDir = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
Set-Location $rootDir

$qyn = Join-Path $rootDir "bin\qyn_native.exe"
$tmpDir = Join-Path $rootDir "TMP\p14_quantum"
if (Test-Path $tmpDir) { Remove-Item $tmpDir -Recurse -Force }
New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null

$exe = Join-Path $tmpDir "p14_quantum.exe"
& $qyn "examples\p14_quantum_native.ydv" -o $exe
if ($LASTEXITCODE -ne 0) { throw "compile failed: $LASTEXITCODE" }

$out = & $exe
$rc = $LASTEXITCODE
($out -join "") -split "(?=CLIFFORD_GHZ |SPINGLASS_6x6 )" | ForEach-Object { Write-Output $_ }
Write-Output ("p14_quantum exit=$rc")
Remove-Item $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
if ($rc -ne 0) { exit 1 }
exit 0
