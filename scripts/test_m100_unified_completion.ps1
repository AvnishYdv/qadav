# scripts/test_m100_unified_completion.ps1
# M100 Unified IR Completion Test Campaign:
#   Phase B: Generics & Monomorphization (+ negative diagnostics)
#   Phase C: Native Float64 & XMM RegAlloc + Spilling + NaN/Inf + Win64 ABI
#   Phase D: Native Tensor2D Foundation (stdlib/tensor_ir.ydv)
#   Phase E: General declare FFI (GetTickCount64, CreateFileA/WriteFile/CloseHandle/DeleteFileA)
#   Phase G: Real stdlib/csv.ydv validation

$ErrorActionPreference = 'Continue'
$utf8NoBom = [System.Text.UTF8Encoding]::new($false)
$rootDir   = Resolve-Path (Join-Path $PSScriptRoot '..')
$compiler  = Join-Path $rootDir 'bin\qyn_native.exe'
if (-not (Test-Path $compiler)) { throw "Missing compiler: $compiler" }

$workDir = Join-Path $rootDir 'tmp_m100_test'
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
    # TEST 1: Phase B - Generics & Monomorphization differential
    $s1 = @'
process identity<T>(T v) -> T {
    yield v .
}
process add_n<T: numeric>(T a, T b) -> T {
    yield a + b .
}
process wrap_add<T: numeric>(T x, T y) -> T {
    yield add_n<T>(identity<T>(x), y) .
}
process main() -> int64 {
    int64 a = identity<int64>(10) .
    int64 b = identity(12) .
    text s = identity<text>("GEN-OK") .
    int64 c = wrap_add<int64>(8, 12) .
    float64 f = wrap_add<float64>(1.5, 2.5) .
    emit s . emit "\n" .
    when f == 4.0 { yield a + b + c . }
    yield 1 .
}
'@
    $f1 = Join-Path $workDir 't1_gen.ydv'
    [IO.File]::WriteAllText($f1, $s1, $utf8NoBom)
    $e1_ir = Join-Path $workDir 't1_ir.exe'; $e1_lg = Join-Path $workDir 't1_lg.exe'
    $bo1 = (& $compiler $f1 --ir-backend -o $e1_ir 2>&1 | Out-String); $b1_ir = $LASTEXITCODE
    & $compiler $f1 --legacy-emitter -o $e1_lg | Out-Null; $b1_lg = $LASTEXITCODE
    $o1_ir = ""; $rc1_ir = -1; $o1_lg = ""; $rc1_lg = -1
    if ($b1_ir -eq 0 -and (Test-Path $e1_ir)) { $o1_ir = (& $e1_ir | Out-String).Trim(); $rc1_ir = $LASTEXITCODE }
    if ($b1_lg -eq 0 -and (Test-Path $e1_lg)) { $o1_lg = (& $e1_lg | Out-String).Trim(); $rc1_lg = $LASTEXITCODE }
    Assert-Cond ($b1_ir -eq 0 -and $b1_lg -eq 0 -and $rc1_ir -eq 42 -and $rc1_lg -eq 42 -and $o1_ir -eq $o1_lg -and $bo1 -match '\[IR-BACKEND\]') `
        "M100 TEST 1: Unified IR Generics & Monomorphization differential" "b=($b1_ir,$b1_lg) exit=($rc1_ir,$rc1_lg) outMatch=$($o1_ir -eq $o1_lg)"

    # TEST 2: Phase B - Generic Negative Diagnostics (arity=5, constraint=10)
    $sn1 = 'process id<T>(T x) -> T { yield x . } process main() -> int64 { yield id<int64, text>(1) . }'
    $sn2 = 'process add_n<T: numeric>(T a, T b) -> T { yield a + b . } process main() -> int64 { text s = add_n<text>("a", "b") . yield 0 . }'
    $fn1 = Join-Path $workDir 'tn1.ydv'; $fn2 = Join-Path $workDir 'tn2.ydv'
    [IO.File]::WriteAllText($fn1, $sn1, $utf8NoBom); [IO.File]::WriteAllText($fn2, $sn2, $utf8NoBom)
    & $compiler $fn1 --ir-backend -o (Join-Path $workDir 'tn1.exe') 2>$null | Out-Null; $rc_n1 = $LASTEXITCODE
    & $compiler $fn2 --ir-backend -o (Join-Path $workDir 'tn2.exe') 2>$null | Out-Null; $rc_n2 = $LASTEXITCODE
    Assert-Cond ($rc_n1 -eq 5 -and $rc_n2 -eq 10) "M100 TEST 2: Generic negative diagnostics (arity=5, numeric_bound=10)" "arityRc=$rc_n1 boundRc=$rc_n2"

    # TEST 3: Phase C - Float64 / XMM RegAlloc, Spilling, Win64 ABI, NaN, Inf, Mixed I64+F64
    $s3 = @'
process fadd(float64 a, float64 b) -> float64 {
    yield a * b + 1.5 .
}
process main() -> int64 {
    float64 x1 = 2.5 .
    float64 x2 = 4.0 .
    float64 x3 = -1.5 .
    float64 x4 = 0.25 .
    float64 x5 = 8.0 .
    float64 x6 = 10.0 .
    float64 r = fadd(x1, x2) + x3 + x4 + x5 / 2.0 + x6 .
    float64 nanv = 0.0 / 0.0 .
    float64 infv = 1.0 / 0.0 .
    int64 score = 0 .
    when r > 24.2 { when r < 24.3 { score = score + 10 . } }
    when (nanv == nanv) == 0 { when (nanv < 1.0) == 0 { score = score + 15 . } }
    when infv > 1000000.0 { score = score + 5 . }
    when (x1 + 2) == 4.5 { score = score + 12 . }
    yield score .
}
'@
    $f3 = Join-Path $workDir 't3_f64.ydv'
    [IO.File]::WriteAllText($f3, $s3, $utf8NoBom)
    $e3_ir = Join-Path $workDir 't3_ir.exe'; $e3_lg = Join-Path $workDir 't3_lg.exe'
    $bo3 = (& $compiler $f3 --ir-backend -o $e3_ir 2>&1 | Out-String); $b3_ir = $LASTEXITCODE
    & $compiler $f3 --legacy-emitter -o $e3_lg | Out-Null; $b3_lg = $LASTEXITCODE
    $rc3_ir = -1; $rc3_lg = -1
    if ($b3_ir -eq 0 -and (Test-Path $e3_ir)) { & $e3_ir | Out-Null; $rc3_ir = $LASTEXITCODE }
    if ($b3_lg -eq 0 -and (Test-Path $e3_lg)) { & $e3_lg | Out-Null; $rc3_lg = $LASTEXITCODE }
    Assert-Cond ($b3_ir -eq 0 -and $b3_lg -eq 0 -and $rc3_ir -eq 42 -and $rc3_lg -eq 42 -and $bo3 -match '\[IR-BACKEND\]') `
        "M100 TEST 3: Native Float64/XMM + Spill + NaN/Inf + Win64 ABI differential" "b=($b3_ir,$b3_lg) exit=($rc3_ir,$rc3_lg)"

    # TEST 4: Phase D - Native Tensor2D IR Foundation (stdlib/tensor_ir.ydv)
    $s4 = @'
import tensor_ir .
process main() -> int64 {
    array<float64> ba = [1.0, 2.0, 3.0, 4.0] .
    array<float64> bb = [5.0, 6.0, 7.0, 8.0] .
    array<float64> bc = [0.0, 0.0, 0.0, 0.0] .
    array<float64> bd = [0.0, 0.0, 0.0, 0.0] .
    Tensor2D a = tensor2d_from_arr(2, 2, ba) .
    Tensor2D b = tensor2d_from_arr(2, 2, bb) .
    Tensor2D c = tensor2d_from_arr(2, 2, bc) .
    Tensor2D d = tensor2d_from_arr(2, 2, bd) .
    int64 rc1 = tensor2d_matmul_into(a, b, c) .
    int64 rc2 = tensor2d_add_into(a, b, d) .
    float64 c00 = tensor2d_get(c, 0, 0) .
    float64 c11 = tensor2d_get(c, 1, 1) .
    float64 d01 = tensor2d_get(d, 0, 1) .
    array<float64> bbad = [1.0, 2.0, 3.0, 4.0, 5.0, 6.0] .
    Tensor2D bad = tensor2d_from_arr(2, 3, bbad) .
    int64 rc_bad = tensor2d_add_into(a, bad, c) .
    when rc1 == 0 { when rc2 == 0 { when rc_bad == -1 {
        when c00 == 19.0 { when c11 == 50.0 { when d01 == 8.0 { yield 42 . } } }
    } } }
    yield 1 .
}
'@
    $f4 = Join-Path $workDir 't4_tensor.ydv'
    [IO.File]::WriteAllText($f4, $s4, $utf8NoBom)
    $e4_ir = Join-Path $workDir 't4_ir.exe'
    $bo4 = (& $compiler $f4 --ir-backend -o $e4_ir 2>&1 | Out-String); $b4_ir = $LASTEXITCODE
    $rc4_ir = -1
    if ($b4_ir -eq 0 -and (Test-Path $e4_ir)) { & $e4_ir | Out-Null; $rc4_ir = $LASTEXITCODE }
    Assert-Cond ($b4_ir -eq 0 -and $rc4_ir -eq 42 -and $bo4 -match '\[IR-BACKEND\]') `
        "M100 TEST 4: Native Tensor2D IR matmul/add/shape-check" "b=$b4_ir exit=$rc4_ir"

    # TEST 5: Phase E - General declare FFI in Unified IR (Win32 GetTickCount64 + CreateFileA/CloseHandle/DeleteFileA)
    $tmpProbe = (Join-Path $workDir 'ffi_probe.txt').Replace('\', '\\')
    $s5 = @"
declare i64 @GetTickCount64()
declare i64 @CreateFileA(i64, i64, i64, i64, i64, i64, i64)
declare i64 @CloseHandle(i64)
declare i64 @DeleteFileA(i64)
process main() -> int64 {
    int64 t0 = GetTickCount64() .
    int64 h = CreateFileA("$tmpProbe", 1073741824, 0, 0, 2, 128, 0) .
    when h == -1 { yield 2 . }
    CloseHandle(h) .
    int64 del_ok = DeleteFileA("$tmpProbe") .
    when t0 > 0 { when del_ok != 0 { yield 42 . } }
    yield 3 .
}
"@
    $f5 = Join-Path $workDir 't5_ffi.ydv'
    [IO.File]::WriteAllText($f5, $s5, $utf8NoBom)
    $e5_ir = Join-Path $workDir 't5_ir.exe'
    $bo5 = (& $compiler $f5 --ir-backend -o $e5_ir 2>&1 | Out-String); $b5_ir = $LASTEXITCODE
    $rc5_ir = -1
    if ($b5_ir -eq 0 -and (Test-Path $e5_ir)) { & $e5_ir | Out-Null; $rc5_ir = $LASTEXITCODE }
    Assert-Cond ($b5_ir -eq 0 -and $rc5_ir -eq 42 -and $bo5 -match '\[IR-BACKEND\]') `
        "M100 TEST 5: General declare Win32 FFI in Unified IR (GetTickCount64 + File API)" "b=$b5_ir exit=$rc5_ir"

    # TEST 6: Phase G - stdlib/csv.ydv real multi-row edge cases
    $s6 = @'
import csv .
process main() -> int64 {
    int64 f_empty = csv_count_fields("") .
    int64 f_one = csv_count_fields("99") .
    int64 f_four = csv_count_fields("0,-42,100,7") .
    int64 c0 = csv_parse_int_field("0,-42,100,7", 0) .
    int64 c1 = csv_parse_int_field("0,-42,100,7", 1) .
    int64 c3 = csv_parse_int_field("0,-42,100,7", 3) .
    when f_empty == 0 && f_one == 1 && f_four == 4 && c0 == 0 && c1 == -42 && c3 == 7 { yield 42 . }
    yield 1 .
}
'@
    $f6 = Join-Path $workDir 't6_csv.ydv'
    [IO.File]::WriteAllText($f6, $s6, $utf8NoBom)
    $e6 = Join-Path $workDir 't6_csv.exe'
    & $compiler $f6 -o $e6 | Out-Null; $b6 = $LASTEXITCODE
    $rc6 = -1
    if ($b6 -eq 0 -and (Test-Path $e6)) { & $e6 | Out-Null; $rc6 = $LASTEXITCODE }
    Assert-Cond ($b6 -eq 0 -and $rc6 -eq 42) "M100 TEST 6: stdlib/csv.ydv edge cases (empty, single, negative)" "b=$b6 exit=$rc6"
}
finally {
    Remove-Item -Path $workDir -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host "M100 Unified Completion Summary: passed=$passed failed=$failed"
if ($failed -gt 0) { exit 1 }
exit 0
