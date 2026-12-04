$ErrorActionPreference = "Stop"
$Root = (Get-Item $PSScriptRoot).Parent.FullName
$Compiler = Join-Path $Root "bin\qyn_native.exe"
$StdlibDir = Join-Path $Root "stdlib"
$CompilerDir = Join-Path $Root "compiler"
$TmpDir = Join-Path $Root "tmp_m116_phase0c"
New-Item -ItemType Directory -Force -Path $TmpDir | Out-Null

$passed = 0
$failed = 0

Write-Host "=== M116 Phase 0C Independent QA & Integration Suite ==="
Write-Host "Compiler: $Compiler (SHA256=$((Get-FileHash $Compiler -Algorithm SHA256).Hash))"

function Invoke-CompileAndRun {
    param(
        [string]$Name,
        [string]$Code,
        [string[]]$ExtraArgs = @("--ir-backend"),
        [string]$Include = $StdlibDir,
        [int]$ExpectedExit = 0,
        [string]$ExpectedStdout = $null
    )
    $src = Join-Path $TmpDir "case.ydv"
    $exe = Join-Path $TmpDir "case.exe"
    [System.IO.File]::WriteAllText($src, $Code, [System.Text.Encoding]::UTF8)

    $prev = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    $cOut = (& $Compiler $src -I $Include @ExtraArgs -o $exe 2>&1 | Out-String).Trim()
    $cRc = $LASTEXITCODE
    $ErrorActionPreference = $prev

    if ($cRc -ne 0) {
        Write-Host "[FAIL] $Name : COMPILE rc=$cRc out=$cOut" -ForegroundColor Red
        $script:failed++
        Remove-Item $src, $exe, "$exe.obj" -Force -ErrorAction SilentlyContinue
        return $null
    }

    $binHash = (Get-FileHash $exe -Algorithm SHA256).Hash
    $psi = [System.Diagnostics.ProcessStartInfo]::new($exe)
    $psi.WorkingDirectory = $TmpDir
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.UseShellExecute = $false
    $p = [System.Diagnostics.Process]::Start($psi)
    $stdout = $p.StandardOutput.ReadToEnd().Trim()
    $stderr = $p.StandardError.ReadToEnd().Trim()
    $p.WaitForExit(15000) | Out-Null
    $rc = $p.ExitCode
    Remove-Item $src, $exe, "$exe.obj" -Force -ErrorAction SilentlyContinue

    if ($rc -ne $ExpectedExit) {
        Write-Host "[FAIL] $Name : RUN rc=$rc (expected $ExpectedExit) stdout='$stdout' stderr='$stderr'" -ForegroundColor Red
        $script:failed++
        return $null
    }
    if (-not [string]::IsNullOrEmpty($ExpectedStdout) -and $stdout -ne $ExpectedStdout) {
        Write-Host "[FAIL] $Name : STDOUT '$stdout' != '$ExpectedStdout'" -ForegroundColor Red
        $script:failed++
        return $null
    }
    Write-Host "[PASS] $Name (rc=$rc, sha256=$($binHash.Substring(0,12))...)" -ForegroundColor Green
    $script:passed++
    return [PSCustomObject]@{ ExitCode = $rc; Stdout = $stdout; Sha256 = $binHash }
}

function Assert-DiagError {
    param(
        [string]$Name,
        [string]$Code,
        [int]$ExpectedCode,
        [string]$ExpectedPattern,
        [string[]]$ExtraArgs = @("--ir-backend")
    )
    $src = Join-Path $TmpDir "diag_case.ydv"
    $exe = Join-Path $TmpDir "diag_case.exe"
    [System.IO.File]::WriteAllText($src, $Code, [System.Text.Encoding]::UTF8)

    $prev = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    $cOut = (& $Compiler $src -I $StdlibDir @ExtraArgs -o $exe 2>&1 | Out-String).Trim()
    $cRc = $LASTEXITCODE
    $ErrorActionPreference = $prev
    Remove-Item $src, $exe, "$exe.obj" -Force -ErrorAction SilentlyContinue

    if ($cRc -ne $ExpectedCode) {
        Write-Host "[FAIL] $Name : rc=$cRc (expected $ExpectedCode) out='$cOut'" -ForegroundColor Red
        $script:failed++
        return
    }
    if ([string]::IsNullOrWhiteSpace($cOut) -or -not ($cOut -match $ExpectedPattern)) {
        Write-Host "[FAIL] $Name : diagnostic '$cOut' did not match '$ExpectedPattern'" -ForegroundColor Red
        $script:failed++
        return
    }
    Write-Host "[PASS] $Name (rc=$cRc, diag='$($cOut.Split("`n")[0])')" -ForegroundColor Green
    $script:passed++
}

# ============================================================================
# 1. CL-23: affirm / deny / logic + stdlib/string.ydv under --ir-backend
# ============================================================================
Write-Host "`n--- [1] CL-23: logic/affirm/deny & stdlib/string.ydv (--ir-backend) ---"
$cl23LogicOnly = @'
process check_logic(logic a, logic b) -> logic {
    when a == affirm && b == deny { yield affirm; }
    yield deny;
}

process main() -> int64 {
    logic t = affirm;
    logic f = deny;
    when t == deny { yield 1; }
    when f == affirm { yield 2; }
    logic r = check_logic(t, f);
    when r == deny { yield 3; }
    yield 0;
}
'@
Invoke-CompileAndRun -Name "CL-23_logic_affirm_deny_only" -Code $cl23LogicOnly -ExpectedExit 0 | Out-Null

$cl23Code = @'
import string;

process check_logic(logic a, logic b) -> logic {
    when a == affirm && b == deny { yield affirm; }
    yield deny;
}

process main() -> int64 {
    logic t = affirm;
    logic f = deny;
    when t == deny { yield 1; }
    when f == affirm { yield 2; }
    logic r = check_logic(t, f);
    when r == deny { yield 3; }

    when text_equals("a", "a") == deny { yield 4; }
    when text_equals("a", "b") == affirm { yield 5; }
    when text_not_equals("a", "b") == deny { yield 6; }
    when text_not_equals("a", "a") == affirm { yield 7; }
    when is_empty_text("") == deny { yield 8; }
    when is_empty_text("x") == affirm { yield 9; }
    when str_byte_len("qadav") != 5 { yield 10; }
    when utf8_is_valid("hello") != 1 { yield 11; }

    yield 0;
}
'@
Invoke-CompileAndRun -Name "CL-23_logic_and_stdlib_string" -Code $cl23Code -ExpectedExit 0 | Out-Null

# ============================================================================
# 2. CL-24: Diagnostic messages for error codes (2, 4, 5, 10, 17, 19, 21, 22, 24)
# ============================================================================
Write-Host "`n--- [2] CL-24: Diagnostic messages & exit codes ---"

Assert-DiagError -Name "CL-24_code2_syntax" -ExpectedCode 2 -ExpectedPattern "Compiler Syntax Error" -Code @'
process main() -> int64 {
    int64 x = ;
    yield 0;
}
'@

Assert-DiagError -Name "CL-24_code4_undeclared" -ExpectedCode 4 -ExpectedPattern "Semantic Error:.*undeclared variable" -Code @'
process main() -> int64 {
    yield missing_var;
}
'@

Assert-DiagError -Name "CL-24_code5_arity" -ExpectedCode 5 -ExpectedPattern "Compiler Error \(code=5\):" -Code @'
process add2(int64 a, int64 b) -> int64 { yield a + b; }
process main() -> int64 {
    yield add2(1);
}
'@

Assert-DiagError -Name "CL-24_code10_type_mismatch" -ExpectedCode 10 -ExpectedPattern "Compiler Error \(code=10\):" -Code @'
record P { x = int64; }
process main() -> int64 {
    P p = record_init P { x = "hi" };
    yield 0;
}
'@

Assert-DiagError -Name "CL-24_code17_const_assign" -ExpectedCode 17 -ExpectedPattern "Compiler Error \(code=17\):" -Code @'
process main() -> int64 {
    const int64 x = 5;
    x = 6;
    yield x;
}
'@

Assert-DiagError -Name "CL-24_code19_borrow_conflict" -ExpectedCode 19 -ExpectedPattern "Compiler Error \(code=19\):" -Code @'
process touch(array<int64> a, array<int64> b) -> int64 { yield 0; }
process main() -> int64 {
    array<int64> xs = [1, 2];
    yield touch(xs, xs);
}
'@

Assert-DiagError -Name "CL-24_code21_dup_match_arm" -ExpectedCode 21 -ExpectedPattern "Compiler Error \(code=21\):" -Code @'
variant Color { | Red | Blue }
process main() -> int64 {
    Color c = variant_init Color(Red);
    match c {
        | Red => { yield 1; }
        | Red => { yield 2; }
        | Blue => { yield 3; }
    }
    yield 0;
}
'@

Assert-DiagError -Name "CL-24_code22_non_exhaustive_match" -ExpectedCode 22 -ExpectedPattern "Compiler Error \(code=22\):" -Code @'
variant Color { | Red | Blue | Green }
process main() -> int64 {
    Color c = variant_init Color(Red);
    match c {
        | Red => { yield 1; }
        | Blue => { yield 2; }
    }
    yield 0;
}
'@

Assert-DiagError -Name "CL-24_code24_ir_unsupported" -ExpectedCode 24 -ExpectedPattern "Compiler Error \(code=24\):" -Code @'
declare i64 @MessageBoxA(i64, i64, i64, i64)
process main() -> int64 {
    yield 0;
}
'@

# ============================================================================
# 3. DEF-03: Exhaustive variant match + negative test on array<int64>
# ============================================================================
Write-Host "`n--- [3] DEF-03: Exhaustive variant match & array<int64> match guard ---"
$def03Pass = @'
variant Shape {
    | Zero
    | Circle(r = int64)
    | Rect(w = int64, h = int64)
}

process area(Shape s) -> int64 {
    int64 out = 0;
    match s {
        | Zero => { out = 0; }
        | Circle(r) => { out = r * r * 3; }
        | Rect(w, h) => { out = w * h; }
    }
    yield out;
}

process main() -> int64 {
    Shape a = variant_init Shape(Zero);
    Shape b = variant_init Shape(Circle = 4);
    Shape c = variant_init Shape(Rect = 5, 6);
    int64 total = area(a) + area(b) + area(c);
    // 0 + 48 + 30 = 78
    when total != 78 { yield 1; }
    yield 0;
}
'@
Invoke-CompileAndRun -Name "DEF-03_exhaustive_variant_match" -Code $def03Pass -ExpectedExit 0 | Out-Null

Assert-DiagError -Name "DEF-03_neg_array_match_rejected" -ExpectedCode 22 -ExpectedPattern "Compiler Error \(code=22\):" -Code @'
variant Color { | Red | Blue }
process main() -> int64 {
    array<int64> arr = [1, 2];
    match arr {
        | Red => { yield 1; }
    }
    yield 0;
}
'@

# ============================================================================
# 4. DEF-06 + Win64 float64 ABI (XMM0..XMM3)
# ============================================================================
Write-Host "`n--- [4] DEF-06 & Win64 float64 ABI (XMM0..XMM3) ---"
$def06RecAndAbi = @'
record Vec2F {
    x = float64;
    y = float64;
}

process sum_f64_4(float64 a, float64 b, float64 c, float64 d) -> float64 {
    yield a + b + c + d;
}

process sum_f64_6(float64 a, float64 b, float64 c, float64 d, float64 e, float64 f) -> float64 {
    yield a + b + c + d + e + f;
}

process main() -> int64 {
    Vec2F v = record_init Vec2F { x = 1.5, y = 2.25 };
    when v.x != 1.5 { yield 1; }
    when v.y != 2.25 { yield 2; }
    v.x = 4.5;
    when v.x != 4.5 { yield 3; }

    float64 s4 = sum_f64_4(1.25, 2.5, 3.75, 4.5);
    when s4 != 12.0 { yield 5; }

    float64 s6 = sum_f64_6(1.0, 2.0, 3.0, 4.0, 5.0, 6.0);
    when s6 != 21.0 { yield 6; }

    yield 0;
}
'@
Invoke-CompileAndRun -Name "DEF-06_record_f64_and_Win64_XMM_ABI" -Code $def06RecAndAbi -ExpectedExit 0 | Out-Null

$def06VarF64 = @'
variant Measurement {
    | None
    | Scalar(val = float64)
}

process main() -> int64 {
    Measurement m = variant_init Measurement(Scalar = 3.5);
    float64 mv = 0.0;
    match m {
        | None => { mv = 0.0; }
        | Scalar(val) => { mv = val; }
    }
    when mv != 3.5 { yield 4; }
    yield 0;
}
'@
Invoke-CompileAndRun -Name "DEF-06_variant_f64_match" -Code $def06VarF64 -ExpectedExit 0 | Out-Null

# ============================================================================
# 5. Agent D regalloc_run bounds guard + Agent C ir_verify (31..34) + ir_optimize (25..28)
# ============================================================================
Write-Host "`n--- [5] Agent D regalloc_run guard & Agent C ir_verify/ir_optimize ---"
$irRegallocCode = @'
import qyn_ir;
import qyn_regalloc;

process main() -> int64 {
    // 1. Agent D: regalloc_run bounds guard (vreg_cnt = 20000 -> spill_cnt == -1)
    IRModule m_oob = ir_mod_new(1, 20000);
    ir_emit(m_oob, 21, 0, -1, 0, -1, 0, 0);
    RegAllocResult ra_oob = regalloc_run(m_oob, 8);
    when ra_oob.spill_cnt != (0 - 1) { yield 10; }

    // 2. Agent C: ir_verify valid ops 31..34
    IRModule m_ok = ir_mod_new(1, 8);
    ir_emit(m_ok, 1, 1, 0, -1, -1, 0, 100);   // v0 = ptr/imm
    ir_emit(m_ok, 1, 1, 1, -1, -1, 0, 1);     // v1 = delta
    ir_emit(m_ok, 31, 1, 2, 0, 1, 0, 0);      // ATOMIC_ADD64
    ir_emit(m_ok, 32, 3, 3, -1, -1, 0, 0);    // LEA_FN (imm=0)
    ir_emit(m_ok, 33, 1, 4, 0, 1, 0, 2);      // ATOMIC_CAS64 (dst=4, s1=0, s2=1, imm=2)
    ir_emit(m_ok, 34, 1, 5, -1, -1, 0, 0);    // CPU_PAUSE (dst=5)
    ir_emit(m_ok, 21, 0, -1, 4, -1, 0, 0);    // RET
    when ir_verify(m_ok) != 0 { yield 11; }

    // 3. Agent C: ir_verify rejects OOB vregs in ops 31..34
    IRModule m_bad31 = ir_mod_new(1, 4);
    ir_emit(m_bad31, 31, 1, 0, 9, 1, 0, 0);
    when ir_verify(m_bad31) != 6 { yield 12; }

    IRModule m_bad32 = ir_mod_new(1, 4);
    ir_emit(m_bad32, 32, 3, 0, -1, -1, 0, -1);
    when ir_verify(m_bad32) != 6 { yield 13; }

    IRModule m_bad33 = ir_mod_new(1, 4);
    ir_emit(m_bad33, 33, 1, 0, 1, 2, 0, 9);
    when ir_verify(m_bad33) != 6 { yield 14; }

    IRModule m_bad34 = ir_mod_new(1, 4);
    ir_emit(m_bad34, 34, 1, 9, -1, -1, 0, 0);
    when ir_verify(m_bad34) != 6 { yield 15; }

    // 4. Agent C: ir_optimize copy-prop + liveness for ops 25..28
    IRModule m_opt = ir_mod_new(1, 10);
    ir_set_vreg_ty(m_opt, 0, 3); ir_set_vreg_ty(m_opt, 1, 3);
    ir_set_vreg_ty(m_opt, 2, 3); ir_set_vreg_ty(m_opt, 3, 3);
    ir_set_vreg_ty(m_opt, 4, 3); ir_set_vreg_ty(m_opt, 5, 3);
    ir_set_vreg_ty(m_opt, 6, 3);
    ir_emit(m_opt, 1, 3, 0, -1, -1, 0, 100);  // v0
    ir_emit(m_opt, 1, 3, 1, -1, -1, 0, 200);  // v1
    ir_emit(m_opt, 2, 3, 2, 0, -1, 0, 0);     // v2 = MOV v0
    ir_emit(m_opt, 25, 3, 3, 2, 1, 0, 0);     // T_MATMUL v3 = v2, v1
    ir_emit(m_opt, 26, 3, 4, 3, 1, 0, 0);     // T_ADD v4 = v3, v1
    ir_emit(m_opt, 27, 3, 5, 4, -1, 0, 0);    // T_RELU v5 = v4
    ir_emit(m_opt, 28, 3, 6, 5, 1, 0, 0);     // T_FUSED_LINEAR_RELU v6 = v5, v1, imm=0
    ir_emit(m_opt, 21, 0, -1, 6, -1, 0, 0);   // RET v6
    int64 changes = ir_optimize(m_opt);
    when changes < 1 { yield 16; }
    when ir_verify(m_opt) != 0 { yield 17; }

    yield 0;
}
'@
Invoke-CompileAndRun -Name "AgentCD_regalloc_guard_ir_verify_31_34_ir_opt_25_28" -Code $irRegallocCode -Include $CompilerDir -ExpectedExit 0 | Out-Null

# ============================================================================
# 6. Differential Testing (--ir-backend vs --ir-backend --no-opt vs --legacy-emitter)
# ============================================================================
Write-Host "`n--- [6] Differential Testing (IR opt vs IR no-opt vs Legacy) ---"
$diffCode = @'
record Pair { a = int64; b = int64; }
variant Op { | Add | Mul | Sub }

process apply_op(Op o, Pair p) -> int64 {
    int64 res = 0;
    match o {
        | Add => { res = p.a + p.b; }
        | Mul => { res = p.a * p.b; }
        | Sub => { res = p.a - p.b; }
    }
    yield res;
}

process main() -> int64 {
    Pair p = record_init Pair { a = 14, b = 5 };
    int64 r1 = apply_op(variant_init Op(Add), p);
    int64 r2 = apply_op(variant_init Op(Mul), p);
    int64 r3 = apply_op(variant_init Op(Sub), p);
    int64 acc = 0;
    for i in 1..6 {
        acc = acc + i * 2;
    }
    emit r1 + r2 + r3 + acc;
    yield (r1 + r2 + r3 + acc) % 97;
}
'@
$rIrOpt = Invoke-CompileAndRun -Name "Diff_ir_opt" -Code $diffCode -ExtraArgs @("--ir-backend") -ExpectedExit 31 -ExpectedStdout "128"
$rIrNoOpt = Invoke-CompileAndRun -Name "Diff_ir_no_opt" -Code $diffCode -ExtraArgs @("--ir-backend", "--no-opt") -ExpectedExit 31 -ExpectedStdout "128"
$rLegacy = Invoke-CompileAndRun -Name "Diff_legacy" -Code $diffCode -ExtraArgs @("--legacy-emitter") -ExpectedExit 31 -ExpectedStdout "128"

if ($null -ne $rIrOpt -and $null -ne $rIrNoOpt -and $null -ne $rLegacy) {
    if ($rIrOpt.Stdout -eq $rIrNoOpt.Stdout -and $rIrOpt.Stdout -eq $rLegacy.Stdout -and $rIrOpt.ExitCode -eq $rLegacy.ExitCode) {
        Write-Host "[PASS] Differential_parity_all_3_backends (stdout='$($rIrOpt.Stdout)', rc=$($rIrOpt.ExitCode))" -ForegroundColor Green
        $script:passed++
    } else {
        Write-Host "[FAIL] Differential_parity_all_3_backends : opt='$($rIrOpt.Stdout)' noopt='$($rIrNoOpt.Stdout)' legacy='$($rLegacy.Stdout)'" -ForegroundColor Red
        $script:failed++
    }
} else {
    Write-Host "[FAIL] Differential_parity_all_3_backends : one or more backends failed" -ForegroundColor Red
    $script:failed++
}

# ============================================================================
# 7. Reproducibility Test (compile twice with --ir-backend, compare SHA-256)
# ============================================================================
Write-Host "`n--- [7] Reproducibility Test (2x --ir-backend SHA-256) ---"
$reproSrc = Join-Path $TmpDir "repro.ydv"
$reproExe1 = Join-Path $TmpDir "repro1.exe"
$reproExe2 = Join-Path $TmpDir "repro2.exe"
[System.IO.File]::WriteAllText($reproSrc, $diffCode, [System.Text.Encoding]::UTF8)

$prev = $ErrorActionPreference
$ErrorActionPreference = "Continue"
& $Compiler $reproSrc -I $StdlibDir --ir-backend -o $reproExe1 2>&1 | Out-Null
$rc1 = $LASTEXITCODE
& $Compiler $reproSrc -I $StdlibDir --ir-backend -o $reproExe2 2>&1 | Out-Null
$rc2 = $LASTEXITCODE
$ErrorActionPreference = $prev

if ($rc1 -eq 0 -and $rc2 -eq 0) {
    $h1 = (Get-FileHash $reproExe1 -Algorithm SHA256).Hash
    $h2 = (Get-FileHash $reproExe2 -Algorithm SHA256).Hash
    if ($h1 -eq $h2) {
        Write-Host "[PASS] Reproducibility_SHA256_identical ($h1)" -ForegroundColor Green
        $script:passed++
    } else {
        Write-Host "[FAIL] Reproducibility_SHA256_mismatch : $h1 != $h2" -ForegroundColor Red
        $script:failed++
    }
} else {
    Write-Host "[FAIL] Reproducibility_compile_failed : rc1=$rc1 rc2=$rc2" -ForegroundColor Red
    $script:failed++
}
Remove-Item $reproSrc, $reproExe1, "$reproExe1.obj", $reproExe2, "$reproExe2.obj" -Force -ErrorAction SilentlyContinue

# ============================================================================
# 8. Fuzzing (>= 15 malformed / edge-case inputs, no crash / 0xC0000005)
# ============================================================================
Write-Host "`n--- [8] Fuzzing (>= 15 malformed / edge-case inputs) ---"
$fuzzCases = @(
    @{ Name = "Fuzz_01_empty"; Bytes = [byte[]]@() },
    @{ Name = "Fuzz_02_whitespace"; Bytes = [System.Text.Encoding]::UTF8.GetBytes("   `r`n`t  ") },
    @{ Name = "Fuzz_03_invalid_utf8"; Bytes = [byte[]]@(0xFF, 0xFE, 0x80, 0xC0, 0xAF, 0x0A) },
    @{ Name = "Fuzz_04_unterminated_str"; Bytes = [System.Text.Encoding]::UTF8.GetBytes('process main() -> int64 { text s = "unterminated; yield 0; }') },
    @{ Name = "Fuzz_05_unknown_tokens"; Bytes = [System.Text.Encoding]::UTF8.GetBytes('process main() -> int64 { int64 x = @@@ $$$ ###; yield x; }') },
    @{ Name = "Fuzz_06_deep_parens"; Bytes = [System.Text.Encoding]::UTF8.GetBytes("process main() -> int64 { int64 x = " + ("(" * 80) + "1" + (")" * 80) + "; yield x; }") },
    @{ Name = "Fuzz_07_deep_braces"; Bytes = [System.Text.Encoding]::UTF8.GetBytes("process main() -> int64 { " + ("when 1 == 1 { " * 40) + "yield 0;" + (" }" * 40) + " }") },
    @{ Name = "Fuzz_08_arity_error"; Bytes = [System.Text.Encoding]::UTF8.GetBytes("process f(int64 a) -> int64 { yield a; } process main() -> int64 { yield f(1, 2, 3); }") },
    @{ Name = "Fuzz_09_type_error"; Bytes = [System.Text.Encoding]::UTF8.GetBytes('record P { x = int64; } process main() -> int64 { P p = record_init P { x = "hello" }; yield 0; }') },
    @{ Name = "Fuzz_10_const_error"; Bytes = [System.Text.Encoding]::UTF8.GetBytes("process main() -> int64 { const int64 c = 1; c = 2; yield c; }") },
    @{ Name = "Fuzz_11_borrow_error"; Bytes = [System.Text.Encoding]::UTF8.GetBytes("process touch(array<int64> a, array<int64> b) -> int64 { yield 0; } process main() -> int64 { array<int64> xs = [1,2]; yield touch(xs, xs); }") },
    @{ Name = "Fuzz_12_use_after_move"; Bytes = [System.Text.Encoding]::UTF8.GetBytes("process main() -> int64 { array<int64> a = [1]; array<int64> b = move a; yield a[0]; }") },
    @{ Name = "Fuzz_13_missing_main"; Bytes = [System.Text.Encoding]::UTF8.GetBytes("process helper() -> int64 { yield 42; }") },
    @{ Name = "Fuzz_14_missing_import"; Bytes = [System.Text.Encoding]::UTF8.GetBytes("import nonexistent_mod_xyz; process main() -> int64 { yield 0; }") },
    @{ Name = "Fuzz_15_dup_symbol"; Bytes = [System.Text.Encoding]::UTF8.GetBytes("process foo() -> int64 { yield 1; } process foo() -> int64 { yield 2; } process main() -> int64 { yield foo(); }") },
    @{ Name = "Fuzz_16_null_bytes"; Bytes = [byte[]]@(0x70, 0x72, 0x6F, 0x63, 0x00, 0x00, 0x7B, 0x7D) }
)

foreach ($fc in $fuzzCases) {
    $fsrc = Join-Path $TmpDir "fuzz.ydv"
    $fexe = Join-Path $TmpDir "fuzz.exe"
    [System.IO.File]::WriteAllBytes($fsrc, $fc.Bytes)

    $prev = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    $fOut = (& $Compiler $fsrc -I $StdlibDir --ir-backend -o $fexe 2>&1 | Out-String).Trim()
    $fRc = $LASTEXITCODE
    $ErrorActionPreference = $prev
    Remove-Item $fsrc, $fexe, "$fexe.obj" -Force -ErrorAction SilentlyContinue

    # Clean non-zero exit code (not 0 and not crash codes like -1073741819 / 0xC0000005 or -1073741571 / 0xC00000FD)
    if ($fRc -gt 0 -and $fRc -lt 256) {
        Write-Host "[PASS] $($fc.Name) (clean rc=$fRc)" -ForegroundColor Green
        $script:passed++
    } else {
        Write-Host "[FAIL] $($fc.Name) : unexpected rc=$fRc out='$fOut'" -ForegroundColor Red
        $script:failed++
    }
}

Remove-Item $TmpDir -Recurse -Force -ErrorAction SilentlyContinue

Write-Host "`n=== M116 Phase 0C Summary: $passed passed, $failed failed ==="
if ($failed -gt 0) { exit 1 } else { exit 0 }
