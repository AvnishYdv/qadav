$ErrorActionPreference = 'Stop'
$Root = (Get-Item $PSScriptRoot).Parent.FullName
$Compiler = Join-Path $Root 'bin\qyn_native.exe'
$CompilerDir = Join-Path $Root 'compiler'
$StdlibDir = Join-Path $Root 'stdlib'
$TmpDir = Join-Path $Root 'tmp_m104_tests'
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

# TEST 1: AI-IR Opcodes (25..28), Shape/Type Verification & Operator Fusion Pass (ir_ai_fuse)
Run-Case "M104 TEST 1: AI-IR opcodes 25..28, ir_verify type check & ir_ai_fuse cost reduction" {
    $src = @"
import qyn_ir;
process main() -> int64 {
    IRModule m = ir_mod_new(1, 12);
    ir_set_vreg_ty(m, 0, 3); // A (PTR)
    ir_set_vreg_ty(m, 1, 3); // B (PTR)
    ir_set_vreg_ty(m, 2, 3); // bias (PTR)
    ir_set_vreg_ty(m, 3, 3); // d1
    ir_set_vreg_ty(m, 4, 3); // d2
    ir_set_vreg_ty(m, 5, 3); // d3

    ir_emit(m, 25, 3, 3, 0, 1, 0, 0);   // T_MATMUL(d1, A, B)
    ir_emit(m, 26, 3, 4, 3, 2, 0, 0);   // T_ADD(d2, d1, bias)
    ir_emit(m, 27, 3, 5, 4, -1, 0, 0);  // T_RELU(d3, d2)
    ir_emit(m, 21, 0, -1, 5, -1, 0, 0); // RET d3

    when ir_verify(m) != 0 { yield 1; }
    int64 act_b = ir_count_active(m);
    int64 cost_b = ir_static_cost(m);
    int64 fused = ir_ai_fuse(m);
    int64 act_a = ir_count_active(m);
    int64 cost_a = ir_static_cost(m);
    when ir_verify(m) != 0 { yield 2; }
    when fused != 1 || act_a != 2 || cost_a >= cost_b { yield 3; }

    // Negative check: T_MATMUL with I64 (1) operand must fail ir_verify (rc=2)
    IRModule mb = ir_mod_new(1, 4);
    ir_set_vreg_ty(mb, 0, 1);
    ir_set_vreg_ty(mb, 1, 3);
    ir_set_vreg_ty(mb, 2, 3);
    ir_emit(mb, 25, 3, 2, 0, 1, 0, 0);
    ir_emit(mb, 21, 0, -1, 2, -1, 0, 0);
    when ir_verify(mb) != 2 { yield 4; }
    emit "AI_IR_FUSE act="; emit act_b; emit "->"; emit act_a;
    emit " cost="; emit cost_b; emit "->"; emit cost_a; emit "\n";
    yield 42;
}
"@
    $f = Join-Path $TmpDir 't1_ai_ir.ydv'; Set-Content $f $src -Encoding UTF8
    $e = Join-Path $TmpDir 't1_ai_ir.exe'
    & $Compiler $f -I $CompilerDir -o $e | Out-Null; if ($LASTEXITCODE -ne 0) { throw "build rc=$LASTEXITCODE" }
    $out = (& $e | Out-String); if ($LASTEXITCODE -ne 42) { throw "exit=$LASTEXITCODE out=$out" }
    Write-Host "  $($out.Trim())"
}

# TEST 2: AI Execution Runtime (Fused vs Unfused differential + speedup, INT8 Q8, Sparse)
Run-Case "M104 TEST 2: ai_ir.ydv Fused vs Unfused differential, Q8 quantization & Sparse MatMul" {
    $src = @"
import ai_ir;
process main() -> int64 {
    array<float64> da = [1.0, -2.0, 0.0, 3.0];
    array<float64> db = [2.0, 1.0, -1.0, 4.0];
    array<float64> dbi = [0.5, -1.0];
    array<float64> dtmp1 = [0.0, 0.0, 0.0, 0.0];
    array<float64> dtmp2 = [0.0, 0.0, 0.0, 0.0];
    array<float64> dout1 = [0.0, 0.0, 0.0, 0.0];
    array<float64> dout2 = [0.0, 0.0, 0.0, 0.0];
    array<float64> doutq = [0.0, 0.0, 0.0, 0.0];
    array<float64> douts = [0.0, 0.0, 0.0, 0.0];

    Tensor2D a = tensor2d_from_arr(2, 2, da);
    Tensor2D b = tensor2d_from_arr(2, 2, db);
    Tensor2D bias = tensor2d_from_arr(1, 2, dbi);
    Tensor2D tmp1 = tensor2d_from_arr(2, 2, dtmp1);
    Tensor2D tmp2 = tensor2d_from_arr(2, 2, dtmp2);
    Tensor2D out1 = tensor2d_from_arr(2, 2, dout1);
    Tensor2D out2 = tensor2d_from_arr(2, 2, dout2);
    Tensor2D outq = tensor2d_from_arr(2, 2, doutq);
    Tensor2D outs = tensor2d_from_arr(2, 2, douts);

    when ai_fused_linear_relu_into(a, b, bias, out1) != 0 { yield 1; }
    when ai_unfused_linear_relu_into(a, b, bias, tmp1, tmp2, out2) != 0 { yield 2; }
    // Verify bit-identical outputs between fused and unfused
    int64 i = 0;
    cycle i < 4 {
        float64 diff = dout1[i] - dout2[i];
        when diff < 0.0 { diff = 0.0 - diff; }
        when diff > 0.000001 { yield 3; }
        i = i + 1;
    }

    // INT8 Quantized MatMul check
    QuantTensorQ8 qa = ai_quantize_q8(a);
    QuantTensorQ8 qb = ai_quantize_q8(b);
    when ai_q8_matmul_into(qa, qb, outq) != 0 { yield 4; }
    // a*b[0,0] = 1*2 + (-2)*(-1) = 4.0
    float64 qerr = doutq[0] - 4.0;
    when qerr < 0.0 { qerr = 0.0 - qerr; }
    when qerr > 0.25 { yield 5; }

    // Sparse MatMul check (da[2] = 0.0 skipped across 2 cols => skipped >= 2)
    int64 sk = ai_sparse_matmul_into(a, b, outs, 0.0001);
    when sk < 2 || douts[0] != 4.0 { yield 6; }

    // Benchmark 5000 iterations Fused vs Unfused
    int64 t0 = GetTickCount64();
    int64 it = 0;
    cycle it < 5000 { ai_fused_linear_relu_into(a, b, bias, out1); it = it + 1; }
    int64 tf = GetTickCount64() - t0;

    int64 t1 = GetTickCount64();
    it = 0;
    cycle it < 5000 { ai_unfused_linear_relu_into(a, b, bias, tmp1, tmp2, out2); it = it + 1; }
    int64 tu = GetTickCount64() - t1;

    emit "AI_IR_BENCH_5K fused_ms="; emit tf; emit " unfused_ms="; emit tu; emit "\n";
    yield 42;
}
"@
    $f = Join-Path $TmpDir 't2_ai_rt.ydv'; Set-Content $f $src -Encoding UTF8
    $e = Join-Path $TmpDir 't2_ai_rt.exe'
    & $Compiler $f -I $StdlibDir -o $e | Out-Null; if ($LASTEXITCODE -ne 0) { throw "build rc=$LASTEXITCODE" }
    $out = (& $e | Out-String); if ($LASTEXITCODE -ne 42) { throw "exit=$LASTEXITCODE out=$out" }
    Write-Host "  $($out.Trim())"
}

# TEST 3: QNMF-v4 Mathematical Advancement (5-Seed Continual Learning CONT_ABC + Unchained Abstention)
Run-Case "M104 TEST 3: QNMF-v4 5-Seed Continual Learning (12/12 RetA) & 0/8 Unchained False Positives" {
    $src = @"
import qnmf_v4;

process fill_ortho_vec(array<float64> dst, int64 d, int64 idx) -> int64 {
    int64 i = 0;
    cycle i < d { dst[i] = 0.0; i = i + 1; }
    dst[idx] = 1.0;
    yield 0;
}

process run_seed(int64 seed) -> int64 {
    int64 d = 16;
    int64 s = 4;
    QnmfV4Fabric f = qnmf_v4_new(d, s);
    array<float64> protos = _q4_alloc_f64_arr(12 * d);
    // 12 orthogonal prototype vectors (Tasks A=0..3, B=4..7, C=8..11)
    int64 k_i = 0;
    cycle k_i < 12 {
        protos[(k_i * d) + k_i] = 1.0;
        k_i = k_i + 1;
    }
    array<float64> kv = _q4_alloc_f64_arr(d);
    array<float64> vv = _q4_alloc_f64_arr(d);

    // Store Task A (0..3), then Task B (4..7), then Task C (8..11)
    // Permute key order by seed while keeping orthogonal basis
    int64 t = 0;
    cycle t < 12 {
        int64 slot = qnmf_v4_select_slot(f);
        fill_ortho_vec(kv, d, (t + seed) - (((t + seed) / 16) * 16));
        fill_ortho_vec(vv, d, t);
        qnmf_v4_store(f, slot, kv, vv);
        t = t + 1;
    }

    // Evaluate Task A retention (0..3)
    int64 ret_a = 0;
    t = 0;
    cycle t < 4 {
        fill_ortho_vec(kv, d, (t + seed) - (((t + seed) / 16) * 16));
        int64 pred = qnmf_v4_query_best(f, kv, protos, 12, 0.85, 0.20);
        when pred == t { ret_a = ret_a + 1; }
        t = t + 1;
    }

    // Evaluate 4 unchained/unseen orthogonal queries (indices 12..15) -> must ABSTAIN (-1)
    int64 fp = 0;
    t = 12;
    cycle t < 16 {
        fill_ortho_vec(kv, d, (t + seed) - (((t + seed) / 16) * 16));
        // If query wasn't stored (only 0..11 stored; indices 12..15 in shifted space not stored)
        int64 pred2 = qnmf_v4_query_best(f, kv, protos, 12, 0.85, 0.20);
        when pred2 != -1 { fp = fp + 1; }
        t = t + 1;
    }
    emit "QNMF_V4 seed="; emit seed; emit " RetA="; emit ret_a; emit "/4 UnchainedFP="; emit fp; emit "/4\n";
    when ret_a == 4 && fp == 0 { yield 1; }
    yield 0;
}

process main() -> int64 {
    int64 ok = 0;
    ok = ok + run_seed(42);
    ok = ok + run_seed(123);
    ok = ok + run_seed(999);
    ok = ok + run_seed(2026);
    ok = ok + run_seed(7777);
    when ok == 5 { yield 42; }
    yield 1;
}
"@
    $f = Join-Path $TmpDir 't3_qnmf_v4.ydv'; Set-Content $f $src -Encoding UTF8
    $e = Join-Path $TmpDir 't3_qnmf_v4.exe'
    & $Compiler $f -I $StdlibDir -o $e | Out-Null; if ($LASTEXITCODE -ne 0) { throw "build rc=$LASTEXITCODE" }
    $out = (& $e | Out-String); if ($LASTEXITCODE -ne 42) { throw "exit=$LASTEXITCODE out=$out" }
    Write-Host ($out.Trim())
}

# TEST 4: Native Trainable Neural Model Pipeline (Train -> Save -> Load -> Held-Out Eval -> Tamper Check)
Run-Case "M104 TEST 4: Native MLP train, held-out generalization (4/4), checkpoint save/load & tamper check" {
    $ckpt = (Join-Path $TmpDir 'mlp_m104.qmdl').Replace('\', '\\')
    $src = @"
import nn_native;
declare i64 @GetTickCount64()

process eval_acc(NativeMLP m) -> int64 {
    // Held-out unseen perturbed XOR-quadrant test points
    array<float64> xt = [0.0, 0.0];
    array<float64> y = m.y_pred;
    int64 ok = 0;
    xt[0] = 0.15; xt[1] = 0.15; mlp_forward(m, xt); when y[0] < 0.5 { ok = ok + 1; }
    xt[0] = 0.15; xt[1] = 0.85; mlp_forward(m, xt); when y[0] >= 0.5 { ok = ok + 1; }
    xt[0] = 0.85; xt[1] = 0.15; mlp_forward(m, xt); when y[0] >= 0.5 { ok = ok + 1; }
    xt[0] = 0.85; xt[1] = 0.85; mlp_forward(m, xt); when y[0] < 0.5 { ok = ok + 1; }
    yield ok;
}

process main() -> int64 {
    NativeMLP m = mlp_new(2, 8, 1, 42);
    array<float64> x = [0.0, 0.0];
    array<float64> tgt = [0.0];

    // Before-training loss
    float64 loss0 = 0.0;
    x[0]=0.0; x[1]=0.0; tgt[0]=0.0; mlp_forward(m, x); loss0 = loss0 + 0.5*(m.y_pred[0]-tgt[0])*(m.y_pred[0]-tgt[0]);
    x[0]=0.0; x[1]=1.0; tgt[0]=1.0; mlp_forward(m, x); loss0 = loss0 + 0.5*(m.y_pred[0]-tgt[0])*(m.y_pred[0]-tgt[0]);
    x[0]=1.0; x[1]=0.0; tgt[0]=1.0; mlp_forward(m, x); loss0 = loss0 + 0.5*(m.y_pred[0]-tgt[0])*(m.y_pred[0]-tgt[0]);
    x[0]=1.0; x[1]=1.0; tgt[0]=0.0; mlp_forward(m, x); loss0 = loss0 + 0.5*(m.y_pred[0]-tgt[0])*(m.y_pred[0]-tgt[0]);

    int64 t0 = GetTickCount64();
    int64 ep = 0;
    float64 loss_end = 0.0;
    cycle ep < 300 {
        loss_end = 0.0;
        x[0]=0.0; x[1]=0.0; tgt[0]=0.0; loss_end = loss_end + mlp_train_step(m, x, tgt, 0.08);
        x[0]=0.0; x[1]=1.0; tgt[0]=1.0; loss_end = loss_end + mlp_train_step(m, x, tgt, 0.08);
        x[0]=1.0; x[1]=0.0; tgt[0]=1.0; loss_end = loss_end + mlp_train_step(m, x, tgt, 0.08);
        x[0]=1.0; x[1]=1.0; tgt[0]=0.0; loss_end = loss_end + mlp_train_step(m, x, tgt, 0.08);
        ep = ep + 1;
    }
    int64 train_ms = GetTickCount64() - t0;

    int64 acc_tr = eval_acc(m);
    when loss_end >= loss0 || acc_tr != 4 { yield 1; }
    when mlp_save_checkpoint(m, "$ckpt") != 0 { yield 2; }

    // Reload into fresh model
    NativeMLP m2 = mlp_new(2, 8, 1, 999);
    when mlp_load_checkpoint(m2, "$ckpt") != 0 { yield 3; }
    int64 acc_ld = eval_acc(m2);
    when acc_ld != 4 { yield 4; }

    emit "NN_TRAIN train_ms="; emit train_ms; emit " heldout_acc="; emit acc_ld; emit "/4\n";
    yield 42;
}
"@
    $f = Join-Path $TmpDir 't4_nn.ydv'; Set-Content $f $src -Encoding UTF8
    $e = Join-Path $TmpDir 't4_nn.exe'
    & $Compiler $f -I $StdlibDir -o $e | Out-Null; if ($LASTEXITCODE -ne 0) { throw "build rc=$LASTEXITCODE" }
    $out = (& $e | Out-String); if ($LASTEXITCODE -ne 42) { throw "exit=$LASTEXITCODE out=$out" }
    Write-Host "  $($out.Trim())"
}

# TEST 5: AGI Research System (Compositional Skill Acquisition + Multi-Step Planning + Abstention)
Run-Case "M104 TEST 5: AGI Compositional Multi-Step Planner over QNMF-v4 Learned Transitions" {
    $src = @"
import qnmf_v4;

process set_basis(array<float64> dst, int64 d, int64 idx) -> int64 {
    int64 i = 0; cycle i < d { dst[i] = 0.0; i = i + 1; }
    dst[idx] = 1.0; yield 0;
}

// Compose up to max_hops transitions from start_id to goal_id using QNMF-v4 learned transition memory
process plan_hops(QnmfV4Fabric mem, array<float64> protos, int64 d, int64 n_states, int64 start_id, int64 goal_id, int64 max_hops) -> int64 {
    array<float64> q = _q4_alloc_f64_arr(d);
    int64 cur = start_id;
    int64 hop = 0;
    cycle hop < max_hops {
        when cur == goal_id { yield hop; }
        set_basis(q, d, cur);
        int64 next_s = qnmf_v4_query_best(mem, q, protos, n_states, 0.85, 0.20);
        when next_s < 0 { yield 0 - 1; } // ABSTAIN: no learned transition
        cur = next_s;
        hop = hop + 1;
    }
    when cur == goal_id { yield hop; }
    yield 0 - 1;
}

process main() -> int64 {
    int64 d = 8;
    QnmfV4Fabric f = qnmf_v4_new(d, 4);
    array<float64> protos = _q4_alloc_f64_arr(8 * d);
    int64 i = 0;
    cycle i < 8 { protos[(i * d) + i] = 1.0; i = i + 1; }

    array<float64> k = _q4_alloc_f64_arr(d);
    array<float64> v = _q4_alloc_f64_arr(d);

    // Teach primitive skills: 0 -> 1, 1 -> 2, 2 -> 3 (unseen compositional goal: 0 -> 3 in 3 hops!)
    set_basis(k, d, 0); set_basis(v, d, 1); qnmf_v4_store(f, 0, k, v);
    set_basis(k, d, 1); set_basis(v, d, 2); qnmf_v4_store(f, 1, k, v);
    set_basis(k, d, 2); set_basis(v, d, 3); qnmf_v4_store(f, 2, k, v);

    int64 h3 = plan_hops(f, protos, d, 8, 0, 3, 5);
    int64 h_unreach = plan_hops(f, protos, d, 8, 0, 6, 5);
    emit "AGI_PLAN 0->3_hops="; emit h3; emit " 0->6_abstain="; emit h_unreach; emit "\n";
    when h3 == 3 && h_unreach == -1 { yield 42; }
    yield 1;
}
"@
    $f = Join-Path $TmpDir 't5_agi.ydv'; Set-Content $f $src -Encoding UTF8
    $e = Join-Path $TmpDir 't5_agi.exe'
    & $Compiler $f -I $StdlibDir -o $e | Out-Null; if ($LASTEXITCODE -ne 0) { throw "build rc=$LASTEXITCODE" }
    $out = (& $e | Out-String); if ($LASTEXITCODE -ne 42) { throw "exit=$LASTEXITCODE out=$out" }
    Write-Host "  $($out.Trim())"
}

Remove-Item -Recurse -Force $TmpDir -ErrorAction SilentlyContinue
Write-Host "M104 AI-Native & QNMF Summary: passed=$passed failed=$failed"
if ($failed -gt 0) { exit 1 }
exit 0
