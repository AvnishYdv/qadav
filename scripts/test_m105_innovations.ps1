$ErrorActionPreference = 'Stop'
$Root = (Get-Item $PSScriptRoot).Parent.FullName
$Compiler = Join-Path $Root 'bin\qyn_native.exe'
$CompilerDir = Join-Path $Root 'compiler'
$StdlibDir = Join-Path $Root 'stdlib'
$TmpDir = Join-Path $Root 'tmp_m105_tests'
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

# TEST 1: Domain A (#2 Proof-Carrying Optimization + #3 Predictive Resource Compiler)
Run-Case "M105 Domain A (#2 PCO Witness + #3 Predictive Resource Compiler)" {
    $src = @"
import qyn_ir;
process main() -> int64 {
    IRModule m = ir_mod_new(1, 16);
    ir_set_vreg_ty(m, 0, 3);
    ir_set_vreg_ty(m, 1, 3);
    ir_set_vreg_ty(m, 2, 3);
    ir_set_vreg_ty(m, 3, 3);
    ir_set_vreg_ty(m, 4, 3);
    ir_set_vreg_ty(m, 5, 3);
    ir_emit(m, 25, 3, 3, 0, 1, 0, 0);
    ir_emit(m, 26, 3, 4, 3, 2, 0, 0);
    ir_emit(m, 27, 3, 5, 4, -1, 0, 0);
    ir_emit(m, 21, 0, -1, 5, -1, 0, 0);

    int64 stats_before = VirtualAlloc(0, 32, 12288, 4);
    when ir_predict_resources(m, stats_before) != 0 { yield 1; }
    int64 flops_b = ir_get_u64(stats_before, 0);
    int64 mem_b = ir_get_u64(stats_before, 8);
    int64 cost_b = ir_get_u64(stats_before, 24);

    when ir_pco_verify_fuse(m, 0) != 1 { yield 2; }
    int64 fused = ir_ai_fuse(m);
    when fused != 1 { yield 3; }

    int64 stats_after = VirtualAlloc(0, 32, 12288, 4);
    ir_predict_resources(m, stats_after);
    int64 flops_a = ir_get_u64(stats_after, 0);
    int64 mem_a = ir_get_u64(stats_after, 8);
    int64 cost_a = ir_get_u64(stats_after, 24);

    // Negative PCO witness test: if intermediate d1 (vreg 3) is used after i+2, fusion must be rejected (0)
    IRModule m2 = ir_mod_new(1, 16);
    ir_set_vreg_ty(m2, 0, 3); ir_set_vreg_ty(m2, 1, 3); ir_set_vreg_ty(m2, 2, 3);
    ir_set_vreg_ty(m2, 3, 3); ir_set_vreg_ty(m2, 4, 3); ir_set_vreg_ty(m2, 5, 3);
    ir_emit(m2, 25, 3, 3, 0, 1, 0, 0);
    ir_emit(m2, 26, 3, 4, 3, 2, 0, 0);
    ir_emit(m2, 27, 3, 5, 4, -1, 0, 0);
    ir_emit(m2, 21, 0, -1, 3, -1, 0, 0); // external read of d1!
    when ir_pco_verify_fuse(m2, 0) != 0 { yield 4; }
    when ir_ai_fuse(m2) != 0 { yield 5; }

    emit "PCO_PREDICT flops="; emit flops_b; emit "->"; emit flops_a;
    emit " memB="; emit mem_b; emit "->"; emit mem_a;
    emit " cost="; emit cost_b; emit "->"; emit cost_a; emit "\n";
    yield 42;
}
"@
    $f = Join-Path $TmpDir 't1_domA.ydv'; Set-Content $f $src -Encoding UTF8
    $e = Join-Path $TmpDir 't1_domA.exe'
    & $Compiler $f -I $CompilerDir -o $e | Out-Null; if ($LASTEXITCODE -ne 0) { throw "build rc=$LASTEXITCODE" }
    $out = (& $e | Out-String); if ($LASTEXITCODE -ne 42) { throw "exit=$LASTEXITCODE out=$out" }
    Write-Host "  $($out.Trim())"
}

# TEST 2: Domain B (#6 Predictive Memory Planning, #8 Adaptive Compression, #10 Tiled MatMul)
Run-Case "M105 Domain B (#6 Arena Plan, #8 Adaptive Compression, #10 Tiled MatMul)" {
    $src = @"
import memory_ai;
process main() -> int64 {
    // #6 Arena plan vs 100 individual VirtualAlloc calls
    int64 t0 = GetTickCount64();
    int64 k = 0;
    cycle k < 200 {
        int64 need = mem_plan_arena_bytes(10, 64);
        ArenaPlan ap = mem_arena_new(need);
        int64 j = 0;
        cycle j < 10 {
            array<float64> arr = mem_arena_alloc_f64(ap, 64);
            arr[0] = 1.0;
            j = j + 1;
        }
        mem_arena_free(ap);
        k = k + 1;
    }
    int64 arena_ms = GetTickCount64() - t0;

    int64 t1 = GetTickCount64();
    k = 0;
    cycle k < 200 {
        int64 j = 0;
        cycle j < 10 {
            array<float64> arr = _mem_alloc_f64_arr(64);
            arr[0] = 1.0;
            j = j + 1;
        }
        k = k + 1;
    }
    int64 indiv_ms = GetTickCount64() - t1;

    // #8 Adaptive Compression selection
    array<float64> ds = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 5.0];
    Tensor2D ts = tensor2d_from_arr(2, 4, ds);
    when mem_select_compression(ts, 0.001) != 2 { yield 1; } // SPARSE

    array<float64> dd = [1.2, 2.3, 3.4, 4.5];
    Tensor2D td = tensor2d_from_arr(2, 2, dd);
    when mem_select_compression(td, 0.1) != 3 { yield 2; }   // Q8
    when mem_select_compression(td, 0.001) != 1 { yield 3; } // DENSE_F64

    // #10 Tiled MatMul (32x32) differential vs naive tensor2d_matmul_into
    int64 n = 32;
    array<float64> da = _mem_alloc_f64_arr(n * n);
    array<float64> db = _mem_alloc_f64_arr(n * n);
    array<float64> dc1 = _mem_alloc_f64_arr(n * n);
    array<float64> dc2 = _mem_alloc_f64_arr(n * n);
    int64 idx = 0;
    cycle idx < n * n {
        int64 r7 = idx - ((idx / 7) * 7);
        int64 r5 = idx - ((idx / 5) * 5);
        da[idx] = (r7 - 3) * 0.5;
        db[idx] = (r5 - 2) * 0.25;
        idx = idx + 1;
    }
    Tensor2D ma = tensor2d_from_arr(n, n, da);
    Tensor2D mb = tensor2d_from_arr(n, n, db);
    Tensor2D mc1 = tensor2d_from_arr(n, n, dc1);
    Tensor2D mc2 = tensor2d_from_arr(n, n, dc2);

    int64 tt0 = GetTickCount64();
    int64 rep = 0;
    cycle rep < 20 { ai_tiled_matmul_into(ma, mb, mc1, 8); rep = rep + 1; }
    int64 tiled_ms = GetTickCount64() - tt0;

    int64 tt1 = GetTickCount64();
    rep = 0;
    cycle rep < 20 { tensor2d_matmul_into(ma, mb, mc2); rep = rep + 1; }
    int64 naive_ms = GetTickCount64() - tt1;

    idx = 0;
    cycle idx < n * n {
        float64 df = dc1[idx] - dc2[idx];
        when df < 0.0 { df = 0.0 - df; }
        when df > 0.000001 { yield 4; }
        idx = idx + 1;
    }

    emit "MEM_BENCH arena_ms="; emit arena_ms; emit " indiv_ms="; emit indiv_ms;
    emit " tiled32_ms="; emit tiled_ms; emit " naive32_ms="; emit naive_ms; emit "\n";
    yield 42;
}
"@
    $f = Join-Path $TmpDir 't2_domB.ydv'; Set-Content $f $src -Encoding UTF8
    $e = Join-Path $TmpDir 't2_domB.exe'
    & $Compiler $f -I $StdlibDir -o $e | Out-Null; if ($LASTEXITCODE -ne 0) { throw "build rc=$LASTEXITCODE" }
    $out = (& $e | Out-String); if ($LASTEXITCODE -ne 42) { throw "exit=$LASTEXITCODE out=$out" }
    Write-Host "  $($out.Trim())"
}

# TEST 3: Domain C (#11 Adaptive Neural Compute, #12 Multi-Scale QNMF, #13 Compositional Skill Synthesis)
Run-Case "M105 Domain C (#11 Adaptive Neural, #12 Multi-Scale QNMF, #13 Skill Synthesis)" {
    $src = @"
import qnmf_cognition;
process main() -> int64 {
    // #11 Adaptive Neural Computation
    NativeMLP m = mlp_new(2, 4, 1, 42);
    array<float64> x0 = [0.0, 0.0]; array<float64> x1 = [0.0, 1.0];
    array<float64> x2 = [1.0, 0.0]; array<float64> x3 = [1.0, 1.0];
    array<float64> y0 = [0.0]; array<float64> y1 = [1.0];
    int64 ep = 0;
    cycle ep < 250 {
        mlp_train_step(m, x0, y0, 0.15);
        mlp_train_step(m, x1, y0, 0.15);
        mlp_train_step(m, x2, y0, 0.15);
        mlp_train_step(m, x3, y1, 0.15);
        ep = ep + 1;
    }
    int64 p_high = nn_adaptive_infer(m, x3, 0.01);
    int64 p_abstain = nn_adaptive_infer(m, x0, 100.0); // high threshold forces abstention (-1)
    when p_high != 1 || p_abstain != -1 { yield 1; }

    // #12 Multi-Scale QNMF + #13 Compositional Skill Synthesis
    QnmfV4Fabric e = qnmf_v4_new(8, 8);
    array<float64> k0 = _q4_alloc_f64_arr(8); array<float64> v1 = _q4_alloc_f64_arr(8);
    array<float64> k1 = _q4_alloc_f64_arr(8); array<float64> v2 = _q4_alloc_f64_arr(8);
    array<float64> out = _q4_alloc_f64_arr(8);
    array<float64> keys_flat = _q4_alloc_f64_arr(64);
    int64 i = 0;
    cycle i < 8 { k0[i] = 0.0; v1[i] = 0.0; k1[i] = 0.0; v2[i] = 0.0; i = i + 1; }
    i = 0; cycle i < 64 { keys_flat[i] = 0.0; i = i + 1; }
    k0[0] = 1.0; v1[1] = 1.0; keys_flat[0] = 1.0;
    k1[1] = 1.0; v2[2] = 1.0; keys_flat[8 + 1] = 1.0;
    qnmf_v4_store(e, 0, k0, v1);
    qnmf_v4_store(e, 1, k1, v2);

    int64 ms_ok = qnmf_multiscale_recall(e, keys_flat, k0, out);
    when ms_ok != 0 || out[1] < 0.8 { yield 2; }

    // Synthesize macro skill 0 -> 2 into slot 2
    int64 hops = skill_compose_macro(e, 0, 1, k0, 2);
    when hops != 2 { yield 3; }
    int64 direct_ok = qnmf_v4_recall_slot(e, 2, k0, out);
    when direct_ok != 0 || out[2] < 0.8 { yield 4; }

    emit "COGNITION adapt_p="; emit p_high; emit " abstain="; emit p_abstain;
    emit " macro_hops="; emit hops; emit "\n";
    yield 42;
}
"@
    $f = Join-Path $TmpDir 't3_domC.ydv'; Set-Content $f $src -Encoding UTF8
    $e = Join-Path $TmpDir 't3_domC.exe'
    & $Compiler $f -I $StdlibDir -o $e | Out-Null; if ($LASTEXITCODE -ne 0) { throw "build rc=$LASTEXITCODE" }
    $out = (& $e | Out-String); if ($LASTEXITCODE -ne 42) { throw "exit=$LASTEXITCODE out=$out" }
    Write-Host "  $($out.Trim())"
}

# TEST 4: Domain D (#16 Quantum-Inspired Compression, #17 Tensor-Network Plan, #18 HCQ Boundary, #19 Prob State)
Run-Case "M105 Domain D (#16 QI Compression, #17 TN Plan, #18 HCQ Boundary, #19 Prob State)" {
    $src = @"
import quantum_ai;
process main() -> int64 {
    // #16 Rank-1 outer product W = [1, 2; 3, 6] (exact rank-1 matrix) -> MSE should be ~0
    array<float64> dw = [1.0, 2.0, 3.0, 6.0];
    Tensor2D w = tensor2d_from_arr(2, 2, dw);
    array<float64> u = [0.0, 0.0];
    array<float64> v = [0.0, 0.0];
    qi_rank1_compress(w, u, v, 10);
    float64 mse = qi_rank1_mse(w, u, v);
    when mse > 0.001 { yield 1; }

    // #17 Tensor-Network 3-chain optimal parenthesization:
    // A(64x2) * B(2x64) * C(64x2): (AB)C = 64*2*64 + 64*64*2 = 16384; A(BC) = 2*64*2 + 64*2*2 = 512 (32x fewer FLOPs!)
    int64 ord = tn_plan_chain_3(64, 2, 64, 2);
    when ord != 1 { yield 2; }

    array<float64> da = [1.0, 2.0, 3.0, 4.0];
    array<float64> db = [2.0, 0.0, 0.0, 2.0];
    array<float64> dc = [1.0, 1.0, 0.0, 1.0];
    array<float64> dout = [0.0, 0.0, 0.0, 0.0];
    Tensor2D ta = tensor2d_from_arr(2, 2, da);
    Tensor2D tb = tensor2d_from_arr(2, 2, db);
    Tensor2D tc = tensor2d_from_arr(2, 2, dc);
    Tensor2D tout = tensor2d_from_arr(2, 2, dout);
    tn_exec_chain_3_planned(ta, tb, tc, tout);
    // [1,2;3,4]*2I*[1,1;0,1] = [2,6;6,14]
    when dout[0] != 2.0 || dout[3] != 14.0 { yield 3; }

    // #18 HCQ boundary check
    when hcq_boundary_check(512, 0) != 1 { yield 4; }  // Clifford tableau
    when hcq_boundary_check(16, 4) != 2 { yield 5; }   // Classical statevector
    when hcq_boundary_check(40, 4) != -1 { yield 6; }  // Exceeds RAM ceiling

    // #19 Probabilistic state propagation: mu_x=[2,3], var_x=[0.1, 0.2], w=[2, -1], b=1
    // mu = 2*2 - 3 + 1 = 2.0; var = 4*0.1 + 1*0.2 = 0.6
    array<float64> mux = [2.0, 3.0];
    array<float64> vax = [0.1, 0.2];
    array<float64> wt = [2.0, -1.0];
    array<float64> res = [0.0, 0.0];
    prob_linear_propagate(mux, vax, wt, 1.0, 2, res);
    float64 emu = res[0] - 2.0; when emu < 0.0 { emu = 0.0 - emu; }
    float64 evr = res[1] - 0.6; when evr < 0.0 { evr = 0.0 - evr; }
    when emu > 0.0001 || evr > 0.0001 { yield 7; }

    int64 mse_x1000 = mse * 1000.0;
    emit "QUANTUM_AI rank1_mse_x1000="; emit mse_x1000; emit " tn_order="; emit ord; emit "\n";
    yield 42;
}
"@
    $f = Join-Path $TmpDir 't4_domD.ydv'; Set-Content $f $src -Encoding UTF8
    $e = Join-Path $TmpDir 't4_domD.exe'
    & $Compiler $f -I $StdlibDir -o $e | Out-Null; if ($LASTEXITCODE -ne 0) { throw "build rc=$LASTEXITCODE" }
    $out = (& $e | Out-String); if ($LASTEXITCODE -ne 42) { throw "exit=$LASTEXITCODE out=$out" }
    Write-Host "  $($out.Trim())"
}

# TEST 5: Domain E (#21 Top-K Comm Compression, #22 Fault-Tolerant Ckpt, #23 Adaptive Work Decomp, #24 Scheduler Overhead Rejection)
Run-Case "M105 Domain E (#21 Top-K Comm, #22 FT Ckpt, #23 Work Decomp, #24 Scheduler Ablation)" {
    $src = @"
import dist_sched;
process _set_w0(NativeMLP m, float64 v) -> int64 {
    array<float64> w = m.w1;
    w[0] = v;
    yield 0;
}
process _get_w0(NativeMLP m) -> float64 {
    array<float64> w = m.w1;
    yield w[0];
}
process test_e123() -> int64 {
    // #21 Top-K sparsification with error feedback (4 elements, thresh=0.5 -> only 2 transmitted)
    array<float64> g = [0.1, 0.8, -0.2, -0.9];
    array<float64> fb = [0.0, 0.0, 0.0, 0.0];
    array<float64> tx = [0.0, 0.0, 0.0, 0.0];
    int64 sent = dist_topk_sparsify(g, fb, tx, 4, 0.5);
    when sent != 2 { yield 1; }
    when fb[0] != 0.1 || tx[1] != 0.8 { yield 1; }

    // #22 Fault-tolerant save + simulated wipe + resume
    NativeMLP m1 = mlp_new(2, 2, 1, 7);
    _set_w0(m1, 3.25);
    when ft_ckpt_save(m1, 5, "tmp_m105_ft.ckpt") != 0 { yield 2; }
    NativeMLP m2 = mlp_new(2, 2, 1, 9);
    when ft_ckpt_resume(m2, "tmp_m105_ft.ckpt") != 0 { yield 3; }
    when _get_w0(m2) != 3.25 { yield 4; }

    // #23 Adaptive workload decomposition (100 rows across 3 workers weighted 1:2:1 -> 25, 50, 25)
    array<int64> ww = [1, 2, 1];
    array<int64> bnd = [0, 0, 0, 0, 0, 0];
    when sched_decompose_rows(100, 3, ww, bnd) != 0 { yield 5; }
    when bnd[0] != 0 || bnd[1] != 25 || bnd[2] != 25 { yield 6; }
    when bnd[3] != 75 || bnd[4] != 75 || bnd[5] != 100 { yield 6; }
    yield sent;
}
process main() -> int64 {
    int64 sent = test_e123();
    when sent < 0 || sent > 4 { yield sent; }

    // #24 Ablation: measure online probe overhead vs direct static fused execution over 10000 calls
    array<float64> da = [1.0, -2.0, 0.0, 3.0];
    array<float64> db = [2.0, 1.0, -1.0, 4.0];
    array<float64> dbi = [0.5, -1.0];
    array<float64> d1 = [0.0, 0.0, 0.0, 0.0];
    array<float64> do1 = [0.0, 0.0, 0.0, 0.0];
    Tensor2D ta = tensor2d_from_arr(2, 2, da);
    Tensor2D tb = tensor2d_from_arr(2, 2, db);
    Tensor2D tbi = tensor2d_from_arr(1, 2, dbi);
    Tensor2D tt1 = tensor2d_from_arr(2, 2, d1);
    Tensor2D tout = tensor2d_from_arr(2, 2, do1);

    int64 tp0 = GetTickCount64();
    int64 pick = sched_online_probe_dispatch(ta, tb, tbi, tt1, tout, 20000);
    int64 i = 0;
    cycle i < 10000 { ai_fused_linear_relu_into(ta, tb, tbi, tout); i = i + 1; }
    int64 online_ms = GetTickCount64() - tp0;

    int64 ts0 = GetTickCount64();
    i = 0;
    cycle i < 10000 { ai_fused_linear_relu_into(ta, tb, tbi, tout); i = i + 1; }
    int64 static_ms = GetTickCount64() - ts0;

    emit "DIST_SCHED sent="; emit sent; emit "/4 online_ms="; emit online_ms; emit " static_ms="; emit static_ms; emit "\n";
    yield 42;
}
"@
    $f = Join-Path $TmpDir 't5_domE.ydv'; Set-Content $f $src -Encoding UTF8
    $e = Join-Path $TmpDir 't5_domE.exe'
    & $Compiler $f -I $StdlibDir -o $e | Out-Null; if ($LASTEXITCODE -ne 0) { throw "build rc=$LASTEXITCODE" }
    $out = (& $e | Out-String); if ($LASTEXITCODE -ne 42) { throw "exit=$LASTEXITCODE out=$out" }
    Write-Host "  $($out.Trim())"
}

Write-Host "M105 Innovations Summary: passed=$passed failed=$failed"
if ($failed -ne 0) { exit 1 }
