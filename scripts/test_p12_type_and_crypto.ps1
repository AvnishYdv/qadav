$ErrorActionPreference = "Stop"
$rootDir = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
Set-Location $rootDir

$qyn = Join-Path $rootDir "bin\qyn_native.exe"
$tmpDir = Join-Path $rootDir "TMP\p12_suite"
if (Test-Path $tmpDir) { Remove-Item $tmpDir -Recurse -Force }
New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$passed = 0
$failed = 0

function Assert-Test($name, $cond, $detail) {
    if ($cond) {
        Write-Host ("  [PASS] {0}: {1}" -f $name, $detail) -ForegroundColor Green
        $script:passed++
    } else {
        Write-Host ("  [FAIL] {0}: {1}" -f $name, $detail) -ForegroundColor Red
        $script:failed++
    }
}

Write-Host "=== P12 TYPE INTELLIGENCE, SHA3-256 & QNMF D=16 SUITE ===" -ForegroundColor Cyan

# 1. Typed arrays & forward-call return-type propagation
$tExe = Join-Path $tmpDir "p12_type.exe"
& $qyn "examples\p12_type_prop_test.ydv" -o $tExe
Assert-Test "B1_Compile_TypedArrays_Fwd" ($LASTEXITCODE -eq 0) "exit=$LASTEXITCODE"
if (Test-Path $tExe) {
    $tOut = (& $tExe) -join ""
    $tRc = $LASTEXITCODE
    Assert-Test "B1_Run_TypedArrays_Fwd" ($tRc -eq 0 -and $tOut -eq "P12-TypedArray|FWD_OK") "exit=$tRc out=$tOut"
} else { Assert-Test "B1_Run_TypedArrays_Fwd" $false "exe missing" }

# 2. Negative type tests (array<float64> vs ["hi"] -> code=10; forward call wrong arity -> code=5)
$prevEap = $ErrorActionPreference
$ErrorActionPreference = "Continue"
$negArr = Join-Path $tmpDir "neg_arr_ty.ydv"
[System.IO.File]::WriteAllText($negArr, "process main() -> int64 { array<float64> bad = [`"hi`"] . yield 0 . }", $utf8NoBom)
$null = & $qyn $negArr -o (Join-Path $tmpDir "neg_arr.exe") 2>&1
Assert-Test "B1_Neg_ArrayTypeMismatch" ($LASTEXITCODE -eq 10) "exit=$LASTEXITCODE (expected 10)"

$negFwd = Join-Path $tmpDir "neg_fwd_ar.ydv"
[System.IO.File]::WriteAllText($negFwd, "process main() -> int64 { yield fwd(1) . } process fwd(int64 a, int64 b) -> int64 { yield a + b . }", $utf8NoBom)
$null = & $qyn $negFwd -o (Join-Path $tmpDir "neg_fwd.exe") 2>&1
Assert-Test "B1_Neg_ForwardCallArity" ($LASTEXITCODE -eq 5) "exit=$LASTEXITCODE (expected 5)"
$ErrorActionPreference = $prevEap

# 3. Native FIPS-202 SHA3-256 NIST test vectors
$sExe = Join-Path $tmpDir "p12_sha3.exe"
& $qyn "examples\p12_sha3_nist_test.ydv" -I "internal\qadav_native" -o $sExe
Assert-Test "B5_Compile_SHA3_FIPS202" ($LASTEXITCODE -eq 0) "exit=$LASTEXITCODE"
if (Test-Path $sExe) {
    $sOut = (& $sExe) -join ""
    $sRc = $LASTEXITCODE
    Assert-Test "B5_Run_SHA3_NIST" ($sRc -eq 0 -and $sOut -match "NIST_FIPS202=PASS") "exit=$sRc out=$sOut"
} else { Assert-Test "B5_Run_SHA3_NIST" $false "exe missing" }

# 4. QNMF D=16 Multi-Slot vs Single-Slot vs Transformer
$qExe = Join-Path $tmpDir "p12_qnmf.exe"
& $qyn "examples\qnmf_p12_multislot_d16.ydv" -o $qExe
Assert-Test "G1_Compile_QNMF_D16" ($LASTEXITCODE -eq 0) "exit=$LASTEXITCODE"
if (Test-Path $qExe) {
    $qOut = (& $qExe) -join ""
    $qRc = $LASTEXITCODE
    Assert-Test "G1_Run_QNMF_D16" ($qRc -eq 0 -and $qOut -match "MultiSlot=32/32") "exit=$qRc"
} else { Assert-Test "G1_Run_QNMF_D16" $false "exe missing" }

Remove-Item $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
Write-Host ("=== P12 SUITE SUMMARY: {0} PASSED, {1} FAILED ===" -f $passed, $failed) -ForegroundColor Cyan
if ($failed -gt 0) { exit 1 }
exit 0
