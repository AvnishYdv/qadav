$ErrorActionPreference = "Stop"
$Root = (Resolve-Path "$PSScriptRoot\..").Path
Set-Location $Root
$Compiler = Join-Path $Root "bin\qyn_native.exe"
$Stdlib = Join-Path $Root "stdlib"
$Tmp = Join-Path $Root "TMP\m119_parity"
if (Test-Path $Tmp) { Remove-Item $Tmp -Recurse -Force }
New-Item -ItemType Directory -Force -Path $Tmp | Out-Null

$passed = 0
$failed = 0

function Run-Pos {
    param([string]$Name, [string]$Code, [int]$ExpectedExit = 0)
    $ydv = Join-Path $Tmp "$Name.ydv"
    $exe = Join-Path $Tmp "$Name.exe"
    [System.IO.File]::WriteAllText($ydv, $Code, [System.Text.Encoding]::UTF8)
    $ErrorActionPreference = "Continue"
    $out = & $Compiler $ydv -I $Stdlib --ir-backend -o $exe 2>&1
    $rc = $LASTEXITCODE
    $ErrorActionPreference = "Stop"
    if ($rc -ne 0) {
        Write-Host "[FAIL] $Name compile rc=$rc : $out" -ForegroundColor Red
        $script:failed++
        return
    }
    $ErrorActionPreference = "Continue"
    $run = & $exe 2>&1
    $rrc = $LASTEXITCODE
    $ErrorActionPreference = "Stop"
    if ($rrc -ne $ExpectedExit) {
        Write-Host "[FAIL] $Name run rc=$rrc (expected $ExpectedExit) : $run" -ForegroundColor Red
        $script:failed++
        return
    }
    Write-Host "[PASS] $Name (rc=$rrc)" -ForegroundColor Green
    $script:passed++
}

function Run-Neg {
    param([string]$Name, [string]$Code, [int]$ExpectedCompileRc)
    $ydv = Join-Path $Tmp "$Name.ydv"
    $exe = Join-Path $Tmp "$Name.exe"
    [System.IO.File]::WriteAllText($ydv, $Code, [System.Text.Encoding]::UTF8)
    $ErrorActionPreference = "Continue"
    $out = & $Compiler $ydv -I $Stdlib --ir-backend -o $exe 2>&1
    $rc = $LASTEXITCODE
    $ErrorActionPreference = "Stop"
    if ($rc -ne $ExpectedCompileRc) {
        Write-Host "[FAIL] $Name compile rc=$rc (expected $ExpectedCompileRc) : $out" -ForegroundColor Red
        $script:failed++
        return
    }
    Write-Host "[PASS] $Name rejected as expected (rc=$rc)" -ForegroundColor Green
    $script:passed++
}

function Run-RuntimeTrap {
    param([string]$Name, [string]$Code)
    $ydv = Join-Path $Tmp "$Name.ydv"
    $exe = Join-Path $Tmp "$Name.exe"
    [System.IO.File]::WriteAllText($ydv, $Code, [System.Text.Encoding]::UTF8)
    $ErrorActionPreference = "Continue"
    $out = & $Compiler $ydv -I $Stdlib --ir-backend -o $exe 2>&1
    $rc = $LASTEXITCODE
    $ErrorActionPreference = "Stop"
    if ($rc -ne 0) {
        Write-Host "[FAIL] $Name compile rc=$rc : $out" -ForegroundColor Red
        $script:failed++
        return
    }
    $ErrorActionPreference = "Continue"
    $run = & $exe 2>&1
    $rrc = $LASTEXITCODE
    $ErrorActionPreference = "Stop"
    if ($rrc -eq 0) {
        Write-Host "[FAIL] $Name expected runtime trap (non-zero rc), got rc=0" -ForegroundColor Red
        $script:failed++
        return
    }
    Write-Host "[PASS] $Name trapped at runtime as expected (rc=$rrc)" -ForegroundColor Green
    $script:passed++
}

# 1. Nested 2-level generic Box<Box<int64>>
Run-Pos -Name "M119_A_Nested2_BoxBoxInt" -Code @'
record Box<T> { val = T; }
process main() -> int64 {
    Box<int64> inner = record_init Box<int64> { val = 99 };
    Box<Box<int64>> outer = record_init Box<Box<int64>> { val = inner };
    Box<int64> u = outer.val;
    when u.val != 99 { yield 1; }
    yield 0;
}
'@

# 2. Nested 3-level generic Box<Box<Box<int64>>>
Run-Pos -Name "M119_A_Nested3_BoxBoxBoxInt" -Code @'
record Box<T> { val = T; }
process main() -> int64 {
    Box<int64> b1 = record_init Box<int64> { val = 42 };
    Box<Box<int64>> b2 = record_init Box<Box<int64>> { val = b1 };
    Box<Box<Box<int64>>> b3 = record_init Box<Box<Box<int64>>> { val = b2 };
    Box<Box<int64>> u2 = b3.val;
    Box<int64> u1 = u2.val;
    when u1.val != 42 { yield 1; }
    yield 0;
}
'@

# 3. Nested generic Pair<int64, float64> inside Box<...>
Run-Pos -Name "M119_A_Nested_PairInBox" -Code @'
record Box<T> { val = T; }
record Pair<A, B> { first = A; second = B; }
process main() -> int64 {
    Pair<int64, float64> p = record_init Pair<int64, float64> { first = 7, second = 2.5 };
    Box<Pair<int64, float64>> bp = record_init Box<Pair<int64, float64>> { val = p };
    Pair<int64, float64> up = bp.val;
    when up.first != 7 { yield 1; }
    yield 0;
}
'@

# 4. Normal right-shift operator >> preserved alongside nested >>
Run-Pos -Name "M119_A_RightShift_Preserved" -Code @'
record Box<T> { val = T; }
process main() -> int64 {
    Box<int64> b1 = record_init Box<int64> { val = 64 };
    Box<Box<int64>> b2 = record_init Box<Box<int64>> { val = b1 };
    Box<int64> u = b2.val;
    int64 s1 = u.val >> 2;
    int64 s2 = 128 >> 3;
    when s1 != 16 { yield 1; }
    when s2 != 16 { yield 2; }
    yield 0;
}
'@

# 5. Unbraced match arm with payload extraction
Run-Pos -Name "M119_B_Unbraced_Match_Payload" -Code @'
variant Option<T> { Some(val = T), None }
process main() -> int64 {
    Option<int64> oi = variant_init Option<int64>(Some = 55);
    match oi {
        | Some(v) => yield v - 55;
        | None => yield 1;
    }
    yield 2;
}
'@

# 6. Unbraced match arm with wildcard
Run-Pos -Name "M119_B_Unbraced_Match_Wildcard" -Code @'
variant Option<T> { Some(val = T), None }
process main() -> int64 {
    Option<int64> on = variant_init Option<int64>(None);
    match on {
        | Some(v) => yield 1;
        | _ => yield 0;
    }
    yield 2;
}
'@

# 7. Braced match arm parity preserved
Run-Pos -Name "M119_B_Braced_Match_Parity" -Code @'
variant Option<T> { Some(val = T), None }
process main() -> int64 {
    Option<int64> oi = variant_init Option<int64>(Some = 55);
    match oi {
        | Some(v) => { yield v - 55; }
        | None => { yield 1; }
    }
    yield 2;
}
'@

# 8. Real stdlib/option.ydv import + opt_is_some + opt_is_none + opt_unwrap_or
Run-Pos -Name "M119_B_Stdlib_Option_Import" -Code @'
import option;
process main() -> int64 {
    Option<int64> oi = variant_init Option<int64>(Some = 55);
    Option<int64> on = variant_init Option<int64>(None);
    when opt_is_some<int64>(oi) != 1 { yield 1; }
    when opt_is_some<int64>(on) != 0 { yield 2; }
    when opt_is_none<int64>(on) != 1 { yield 3; }
    when opt_is_none<int64>(oi) != 0 { yield 4; }
    when opt_unwrap_or<int64>(oi, 99) != 55 { yield 5; }
    when opt_unwrap_or<int64>(on, 99) != 99 { yield 6; }
    yield 0;
}
'@

# 9. Negative: non-exhaustive match rejected (code 22)
Run-Neg -Name "M119_NEG_NonExhaustive_Match" -ExpectedCompileRc 22 -Code @'
variant Option<T> { Some(val = T), None }
process main() -> int64 {
    Option<int64> oi = variant_init Option<int64>(Some = 1);
    match oi {
        | Some(v) => yield 0;
    }
    yield 0;
}
'@

# 10. Negative: generic arity mismatch rejected (code 5)
Run-Neg -Name "M119_NEG_Generic_Arity_Mismatch" -ExpectedCompileRc 5 -Code @'
record Pair<A, B> { first = A; second = B; }
process main() -> int64 {
    Pair<int64> p = record_init Pair<int64> { first = 1, second = 2 };
    yield 0;
}
'@

# 11. Runtime bounds trap on array out-of-bounds access
Run-RuntimeTrap -Name "M119_NEG_Array_Bounds_Trap" -Code @'
process main() -> int64 {
    array<int64> arr = [10, 20, 30];
    int64 bad = arr[99];
    yield bad;
}
'@

Write-Host ""
Write-Host "M119 Parity Summary: PASSED=$passed FAILED=$failed TOTAL=$($passed + $failed)"
if ($failed -ne 0) { exit 1 }
exit 0
