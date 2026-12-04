# scripts/test_native_collections.ps1
# Pure-Qadav Native Collections (Vector, HashMap, RingBuffer) Suite via qyn_native.exe --ir-backend
$ErrorActionPreference = "Stop"
$rootDir = (Get-Item $PSScriptRoot).Parent.FullName
$qyn = Join-Path $rootDir "bin\qyn_native.exe"
$stdlibDir = Join-Path $rootDir "stdlib"
$tmpDir = Join-Path $rootDir "TMP\native_coll_tests"
New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null

$ydv = Join-Path $stdlibDir "collections.ydv"
$exe = Join-Path $tmpDir "collections_self.exe"
& $qyn $ydv -I $stdlibDir --ir-backend -o $exe
if ($LASTEXITCODE -ne 0) { throw "Compilation failed: $LASTEXITCODE" }
& $exe
if ($LASTEXITCODE -ne 1) { throw "Unexpected exit code: $LASTEXITCODE (expected 1 from collections.ydv self-test)" }
Remove-Item $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
exit 0
