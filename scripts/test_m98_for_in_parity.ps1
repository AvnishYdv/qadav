# scripts/test_m98_for_in_parity.ps1
# M98 Unified IR Backend Parity Test Suite: for-in range & collection loops
$ErrorActionPreference = 'Continue'
$utf8NoBom = [System.Text.UTF8Encoding]::new($false)
$rootDir   = Resolve-Path (Join-Path $PSScriptRoot '..')
$compiler  = Join-Path $rootDir 'bin\qyn_native.exe'
if (-not (Test-Path $compiler)) { throw "Missing compiler: $compiler" }

$workDir = Join-Path $rootDir 'tmp_m98_test'
New-Item -ItemType Directory -Path $workDir -Force | Out-Null

$passed = 0
$failed = 0

function Assert-Cond($cond, $name, $detail) {
    if ($cond) {
        Write-Host "[PASS] $name ($detail)"
        $script:passed++
    } else {
        Write-Host "[FAIL] $name ($detail)"
        $script:failed++
    }
}

try {
    # TEST 1: Range loop for i in 1..10 with continue + break (differential)
    $s1 = @'
process main() -> int64 {
    int64 sum = 0 .
    for i in 1..10 {
        int64 rem = i - (i / 2) * 2 .
        when rem == 0 { continue . }
        when i > 7 { break . }
        sum = sum + i .
        emit i .
    }
    yield sum .
}
'@
    $f1 = Join-Path $workDir 't1_range.ydv'
    [System.IO.File]::WriteAllText($f1, $s1, $utf8NoBom)
    $e1_ir = Join-Path $workDir 't1_ir.exe'
    $e1_lg = Join-Path $workDir 't1_lg.exe'
    & $compiler $f1 --ir-backend -o $e1_ir | Out-Null; $b1_ir = $LASTEXITCODE
    & $compiler $f1 --legacy-emitter -o $e1_lg | Out-Null; $b1_lg = $LASTEXITCODE
    $o1_ir = ""; $rc1_ir = -1; $o1_lg = ""; $rc1_lg = -1
    if ($b1_ir -eq 0 -and (Test-Path $e1_ir)) { $o1_ir = (& $e1_ir | Out-String).Trim(); $rc1_ir = $LASTEXITCODE }
    if ($b1_lg -eq 0 -and (Test-Path $e1_lg)) { $o1_lg = (& $e1_lg | Out-String).Trim(); $rc1_lg = $LASTEXITCODE }
    Assert-Cond ($b1_ir -eq 0 -and $b1_lg -eq 0 -and $rc1_ir -eq 16 -and $rc1_lg -eq 16 -and $o1_ir -eq $o1_lg) "M98 TEST 1: for-in range + break/continue differential" "b=($b1_ir,$b1_lg) exit=($rc1_ir,$rc1_lg) outMatch=$($o1_ir -eq $o1_lg)"

    # TEST 2: Collection loop for x in array<int64> & array<text> (differential)
    $s2 = @'
process main() -> int64 {
    array<int64> nums = [10, 20, 30, 40] .
    int64 total = 0 .
    for x in nums {
        when x == 30 { continue . }
        total = total + x .
    }
    array<text> words = ["alpha", "beta", "gamma"] .
    for w in words {
        emit w .
        emit "\n" .
    }
    yield total .
}
'@
    $f2 = Join-Path $workDir 't2_arr.ydv'
    [System.IO.File]::WriteAllText($f2, $s2, $utf8NoBom)
    $e2_ir = Join-Path $workDir 't2_ir.exe'
    $e2_lg = Join-Path $workDir 't2_lg.exe'
    & $compiler $f2 --ir-backend -o $e2_ir | Out-Null; $b2_ir = $LASTEXITCODE
    & $compiler $f2 --legacy-emitter -o $e2_lg | Out-Null; $b2_lg = $LASTEXITCODE
    $o2_ir = ""; $rc2_ir = -1; $o2_lg = ""; $rc2_lg = -1
    if ($b2_ir -eq 0 -and (Test-Path $e2_ir)) { $o2_ir = (& $e2_ir | Out-String).Trim(); $rc2_ir = $LASTEXITCODE }
    if ($b2_lg -eq 0 -and (Test-Path $e2_lg)) { $o2_lg = (& $e2_lg | Out-String).Trim(); $rc2_lg = $LASTEXITCODE }
    Assert-Cond ($b2_ir -eq 0 -and $b2_lg -eq 0 -and $rc2_ir -eq 70 -and $rc2_lg -eq 70 -and $o2_ir -eq $o2_lg) "M98 TEST 2: for-in array<int64> & array<text> differential" "b=($b2_ir,$b2_lg) exit=($rc2_ir,$rc2_lg) outMatch=$($o2_ir -eq $o2_lg)"

    # TEST 3: Nested for loops (differential)
    $s3 = @'
process main() -> int64 {
    int64 acc = 0 .
    for i in 1..4 {
        for j in 1..3 {
            acc = acc + (i * 10 + j) .
        }
    }
    yield acc .
}
'@
    $f3 = Join-Path $workDir 't3_nested.ydv'
    [System.IO.File]::WriteAllText($f3, $s3, $utf8NoBom)
    $e3_ir = Join-Path $workDir 't3_ir.exe'
    $e3_lg = Join-Path $workDir 't3_lg.exe'
    & $compiler $f3 --ir-backend -o $e3_ir | Out-Null; $b3_ir = $LASTEXITCODE
    & $compiler $f3 --legacy-emitter -o $e3_lg | Out-Null; $b3_lg = $LASTEXITCODE
    $rc3_ir = -1; $rc3_lg = -1
    if ($b3_ir -eq 0 -and (Test-Path $e3_ir)) { & $e3_ir | Out-Null; $rc3_ir = $LASTEXITCODE }
    if ($b3_lg -eq 0 -and (Test-Path $e3_lg)) { & $e3_lg | Out-Null; $rc3_lg = $LASTEXITCODE }
    Assert-Cond ($b3_ir -eq 0 -and $b3_lg -eq 0 -and $rc3_ir -eq 129 -and $rc3_lg -eq 129) "M98 TEST 3: nested for-in range differential" "b=($b3_ir,$b3_lg) exit=($rc3_ir,$rc3_lg)"
}
finally {
    Remove-Item -Path $workDir -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host "M98 Parity Summary: passed=$passed failed=$failed"
if ($failed -gt 0) { exit 1 }
exit 0
