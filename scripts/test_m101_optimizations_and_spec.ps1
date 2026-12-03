$ErrorActionPreference = 'Stop'
$Compiler = Join-Path $PSScriptRoot '..\bin\qyn_native.exe'
$TmpDir = Join-Path $PSScriptRoot '..\tmp_m101_tests'
New-Item -ItemType Directory -Force -Path $TmpDir | Out-Null

$passed = 0
$failed = 0

function Run-Case($Name, [scriptblock]$Body) {
    try {
        & $Body
        Write-Host "[PASS] $Name"
        $script:passed++
    } catch {
        Write-Host "[FAIL] $Name : $_"
        $script:failed++
    }
}

# TEST 1: Multi-block Const/CopyProp + Algebraic/StrengthRed + CFG-Simp + Multi-block DCE
Run-Case "M101 TEST 1: Multi-block IR optimization differential + size reduction" {
    $src = @"
process compute(int64 x) -> int64 {
    int64 dead1 = x * 17 + 99;
    int64 a = x + 0;
    int64 b = a * 1;
    int64 c = b * 64;
    int64 d = c ^ c;
    int64 acc = 0;
    int64 i = 0;
    cycle i < 10 {
        int64 dead_loop = i * 31 + 7;
        when 2 + 3 == 5 {
            acc = acc + c + d + i;
        } otherwise {
            acc = acc + 99999;
        }
        i = i + 1;
    }
    yield acc;
}
process main() -> int64 {
    int64 r = compute(3);
    emit r;
    yield 0;
}
"@
    $ydv = Join-Path $TmpDir 't1_opt.ydv'
    Set-Content -Path $ydv -Value $src -Encoding UTF8
    $exeOpt = Join-Path $TmpDir 't1_opt.exe'
    $exeNo = Join-Path $TmpDir 't1_noopt.exe'
    & $Compiler $ydv -o $exeOpt | Out-Null; if ($LASTEXITCODE -ne 0) { throw "opt build rc=$LASTEXITCODE" }
    & $Compiler $ydv --no-opt -o $exeNo | Out-Null; if ($LASTEXITCODE -ne 0) { throw "noopt build rc=$LASTEXITCODE" }
    $outOpt = (& $exeOpt).Trim(); $rcOpt = $LASTEXITCODE
    $outNo = (& $exeNo).Trim(); $rcNo = $LASTEXITCODE
    if ($rcOpt -ne 0 -or $rcNo -ne 0 -or $outOpt -ne $outNo -or $outOpt -ne "1965") {
        throw "mismatch opt=($outOpt,$rcOpt) noopt=($outNo,$rcNo)"
    }
}

# TEST 2: Soundness of Local CSE under vreg reassignment
Run-Case "M101 TEST 2: CSE soundness under variable reassignment" {
    $src = @"
process test_cse(int64 x, int64 y) -> int64 {
    int64 a = x + y;
    x = x + 10;
    int64 b = x + y;
    yield a * 100 + b;
}
process main() -> int64 {
    int64 v = test_cse(2, 3);
    emit v;
    yield 0;
}
"@
    $ydv = Join-Path $TmpDir 't2_cse.ydv'
    Set-Content -Path $ydv -Value $src -Encoding UTF8
    $exeOpt = Join-Path $TmpDir 't2_cse_opt.exe'
    $exeNo = Join-Path $TmpDir 't2_cse_noopt.exe'
    & $Compiler $ydv -o $exeOpt | Out-Null; if ($LASTEXITCODE -ne 0) { throw "opt build rc=$LASTEXITCODE" }
    & $Compiler $ydv --no-opt -o $exeNo | Out-Null; if ($LASTEXITCODE -ne 0) { throw "noopt build rc=$LASTEXITCODE" }
    $outOpt = (& $exeOpt).Trim()
    $outNo = (& $exeNo).Trim()
    # a = 5, x = 12, b = 15 => 515
    if ($outOpt -ne "515" -or $outNo -ne "515") {
        throw "CSE unsound! opt=$outOpt noopt=$outNo expected=515"
    }
}

# TEST 3: Phase C Static Cost Model & Cost-Aware CSE Ablation (via qyn_ir + qyn_regalloc)
Run-Case "M101 TEST 3: Phase C ir_static_cost & Cost-Aware CSE ablation" {
    $src = @"
import qyn_ir;
import qyn_regalloc;

process helper(int64 z) -> int64 { yield z + 1; }

process main() -> int64 {
    // Build a loop-containing IRModule with dead ops, algebraic ops, and a cheap ADD across CALL
    IRModule m = ir_mod_new(2, 16);
    ir_set_vreg_ty(m, 0, 1);
    ir_set_vreg_ty(m, 1, 1);
    ir_set_vreg_ty(m, 2, 1);
    ir_set_vreg_ty(m, 3, 1);
    ir_set_vreg_ty(m, 4, 1);
    ir_set_vreg_ty(m, 5, 1);
    ir_set_vreg_ty(m, 6, 1);

    // Block 0: entry -> JMP blk 1
    ir_emit(m, 1, 1, 0, -1, -1, 0, 10);   // v0 = 10
    ir_emit(m, 1, 1, 1, -1, -1, 0, 64);   // v1 = 64
    ir_emit(m, 5, 1, 2, 0, 1, 0, 0);      // v2 = v0 * 64 (strength-reduced & folded to 640)
    ir_emit(m, 1, 1, 3, -1, -1, 0, 999);  // v3 = 999 (dead)
    ir_emit(m, 19, 0, -1, -1, -1, 0, 1);  // JMP 1

    // Block 1: loop body with cheap ADD across CALL (Cost-Aware CSE keeps recompute instead of spilling across CALL)
    ir_emit(m, 3, 1, 4, 0, 2, 1, 0);      // v4 = v0 + v2
    int64 cid = ir_emit(m, 18, 1, 5, 0, 0, 1, 0); // CALL
    ir_set_inst_flags(m, cid, 0);
    ir_emit(m, 3, 1, 6, 0, 2, 1, 0);      // v6 = v0 + v2 (across CALL -> Cost-Aware CSE skips!)
    ir_emit(m, 21, 0, -1, 6, -1, 1, 0);   // RET v6

    int64 act_before = ir_count_active(m);
    int64 cost_before = ir_static_cost(m);
    int64 chg = ir_optimize(m);
    int64 act_after = ir_count_active(m);
    int64 cost_after = ir_static_cost(m);

    emit act_before;
    emit act_after;
    emit cost_before;
    emit cost_after;
    when act_after < act_before && cost_after < cost_before && chg > 0 {
        yield 42;
    }
    yield 1;
}
"@
    $ydv = Join-Path $TmpDir 't3_cost.ydv'
    Set-Content -Path $ydv -Value $src -Encoding UTF8
    $exe = Join-Path $TmpDir 't3_cost.exe'
    & $Compiler $ydv -I (Join-Path $PSScriptRoot '..\compiler') -o $exe | Out-Null; if ($LASTEXITCODE -ne 0) { throw "build rc=$LASTEXITCODE" }
    $out = (& $exe) -join "`n"
    $rc = $LASTEXITCODE
    if ($rc -ne 42) { throw "cost test rc=$rc out=$out" }
}

# TEST 4: Language Spec Positive & Boundary Semantics (Precedence, i64 boundaries, NaN/Inf)
Run-Case "M101 TEST 4: Spec boundary semantics (precedence, i64, NaN/Inf)" {
    $src = @"
process main() -> int64 {
    int64 p1 = 1 + 2 * 3;
    int64 p2 = (1 + 2) * 3;
    int64 max_i = 9223372036854775807;
    int64 min_i = -9223372036854775807 - 1;
    float64 z = 0.0;
    float64 nan_v = z / z;
    int64 ok = 1;
    when p1 != 7 { ok = 0; }
    when p2 != 9 { ok = 0; }
    when max_i <= min_i { ok = 0; }
    when nan_v == nan_v { ok = 0; }
    when nan_v < 1.0 { ok = 0; }
    when ok == 1 { yield 42; }
    yield 1;
}
"@
    $ydv = Join-Path $TmpDir 't4_spec.ydv'
    Set-Content -Path $ydv -Value $src -Encoding UTF8
    $exe = Join-Path $TmpDir 't4_spec.exe'
    & $Compiler $ydv -o $exe | Out-Null; if ($LASTEXITCODE -ne 0) { throw "build rc=$LASTEXITCODE" }
    & $exe | Out-Null
    if ($LASTEXITCODE -ne 42) { throw "spec boundary rc=$LASTEXITCODE" }
}

# TEST 5: Negative compiler diagnostics (const=17, move=16, scope=4, bounds=99)
Run-Case "M101 TEST 5: Negative diagnostics & runtime bounds trap" {
    $c_src = "process main() -> int64 { const int64 x = 1; x = 2; yield x; }"
    $m_src = "process main() -> int64 { int64 x = 1; int64 y = move x; yield x + y; }"
    $s_src = "process main() -> int64 { yield unknown_var; }"
    $b_src = "process main() -> int64 { array<int64> a = [1, 2]; yield a[5]; }"

    $f1 = Join-Path $TmpDir 'neg_const.ydv'; Set-Content $f1 $c_src -Encoding UTF8
    $f2 = Join-Path $TmpDir 'neg_move.ydv';  Set-Content $f2 $m_src -Encoding UTF8
    $f3 = Join-Path $TmpDir 'neg_scope.ydv'; Set-Content $f3 $s_src -Encoding UTF8
    $f4 = Join-Path $TmpDir 'neg_oob.ydv';   Set-Content $f4 $b_src -Encoding UTF8
    $e4 = Join-Path $TmpDir 'neg_oob.exe'

    $prevEap = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    & $Compiler $f1 -o (Join-Path $TmpDir 'n1.exe') 2>$null | Out-Null; $rc1 = $LASTEXITCODE
    & $Compiler $f2 -o (Join-Path $TmpDir 'n2.exe') 2>$null | Out-Null; $rc2 = $LASTEXITCODE
    & $Compiler $f3 -o (Join-Path $TmpDir 'n3.exe') 2>$null | Out-Null; $rc3 = $LASTEXITCODE
    $ErrorActionPreference = $prevEap
    & $Compiler $f4 -o $e4 | Out-Null; if ($LASTEXITCODE -ne 0) { throw "oob build rc=$LASTEXITCODE" }
    & $e4 | Out-Null; $rc4 = $LASTEXITCODE

    if ($rc1 -ne 17 -or $rc2 -ne 16 -or $rc3 -ne 4 -or $rc4 -ne 99) {
        throw "unexpected codes: const=$rc1(17) move=$rc2(16) scope=$rc3(4) oob=$rc4(99)"
    }
}

Remove-Item -Recurse -Force $TmpDir -ErrorAction SilentlyContinue
Write-Host "M101 Opt & Spec Summary: passed=$passed failed=$failed"
if ($failed -gt 0) { exit 1 }
exit 0
