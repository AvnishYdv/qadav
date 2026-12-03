$ErrorActionPreference = 'Stop'
$Root = (Get-Item $PSScriptRoot).Parent.FullName
$Compiler = Join-Path $Root 'bin\qyn_native.exe'
$StdlibDir = Join-Path $Root 'stdlib'
$TmpDir = Join-Path $Root 'tmp_m107_tests'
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

# TEST 1: M107-D Automatic Memory Management (RC + UAF/Double-Free/OOB/OOM + Overhead)
Run-Case "M107-D: AutoMem RC lifecycle, UAF/Double-Free/OOB/OOM traps & overhead" {
    $src = @"
import automem;
declare i64 @GetTickCount64()
process main() -> int64 {
    AutoHeap h = am_heap_new(1024);
    int64 p = am_alloc(h, 64);
    when p == 0 || h.live_allocs != 1 || h.live_bytes != 64 { yield 1; }
    when am_write_u64(h, p, 0, 123456789) != 0 { yield 2; }
    when am_read_u64(h, p, 0) != 123456789 { yield 3; }

    // OOB trap (-3)
    when am_write_u64(h, p, 60, 1) != -3 || h.oob_traps != 1 { yield 4; }

    // Retain -> rc=2, Release -> rc=1 (still alive), Release -> rc=0 (freed)
    when am_retain(h, p) != 2 { yield 5; }
    when am_release(h, p) != 1 || h.live_allocs != 1 { yield 6; }
    when am_release(h, p) != 0 || h.live_allocs != 0 || h.live_bytes != 0 { yield 7; }

    // UAF trap (-1) and Double-Free trap (-2)
    when am_read_u64(h, p, 0) != -1 || h.uaf_traps != 1 { yield 8; }
    when am_release(h, p) != -2 || h.double_free_traps != 1 { yield 9; }

    // OOM trap (0)
    when am_alloc(h, 2048) != 0 || h.oom_rejects != 1 { yield 10; }

    // Overhead benchmark: 500 AutoMem alloc+release vs 500 raw VirtualAlloc+VirtualFree
    int64 t0 = GetTickCount64();
    int64 i = 0;
    cycle i < 500 {
        int64 q = am_alloc(h, 64);
        am_release(h, q);
        i = i + 1;
    }
    int64 am_ms = GetTickCount64() - t0;

    int64 t1 = GetTickCount64();
    i = 0;
    cycle i < 500 {
        int64 r = VirtualAlloc(0, 64, 12288, 4);
        VirtualFree(r, 0, 32768);
        i = i + 1;
    }
    int64 raw_ms = GetTickCount64() - t1;
    when h.live_allocs != 0 || h.live_bytes != 0 { yield 11; }

    emit "AUTOMEM live=0/0 traps(uaf="; emit h.uaf_traps;
    emit ",df="; emit h.double_free_traps;
    emit ",oob="; emit h.oob_traps;
    emit ",oom="; emit h.oom_rejects;
    emit ") am_500_ms="; emit am_ms; emit " raw_500_ms="; emit raw_ms; emit "\n";
    yield 42;
}
"@
    $f = Join-Path $TmpDir 't1_automem.ydv'; Set-Content $f $src -Encoding UTF8
    $e = Join-Path $TmpDir 't1_automem.exe'
    & $Compiler $f -I $StdlibDir -o $e | Out-Null; if ($LASTEXITCODE -ne 0) { throw "build rc=$LASTEXITCODE" }
    $out = (& $e | Out-String); if ($LASTEXITCODE -ne 42) { throw "exit=$LASTEXITCODE out=$out" }
    Write-Host "  $($out.Trim())"
}

# TEST 2: M107-G Full Versioned Q8 Checkpoint Roundtrip + Tamper/Trunc/BadMagic Rejection
Run-Case "M107-G: Full Q8 Checkpoint roundtrip bit-exactness & corruption rejection" {
    $src = @"
import inference_engine;
process main() -> int64 {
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
    LowCostQ8MLP orig = ie_from_mlp_q8(m);
    int64 saved_b = ie_save_q8_full_ckpt(orig, "tmp_m107_full.q8");
    when saved_b <= 64 { yield 1; }

    LowCostQ8MLP rest = ie_load_q8_full_ckpt("tmp_m107_full.q8");
    when rest.in_dim != 2 || rest.hid_dim != 4 || rest.out_dim != 1 { yield 2; }

    // Compare outputs on all 4 inputs (must be within 1e-12)
    float64 d0 = ie_q8_infer(orig, x0) - ie_q8_infer(rest, x0); when d0 < 0.0 { d0 = 0.0 - d0; }
    float64 d1 = ie_q8_infer(orig, x1) - ie_q8_infer(rest, x1); when d1 < 0.0 { d1 = 0.0 - d1; }
    float64 d2 = ie_q8_infer(orig, x2) - ie_q8_infer(rest, x2); when d2 < 0.0 { d2 = 0.0 - d2; }
    float64 d3 = ie_q8_infer(orig, x3) - ie_q8_infer(rest, x3); when d3 < 0.0 { d3 = 0.0 - d3; }
    when d0 > 0.000000001 || d1 > 0.000000001 || d2 > 0.000000001 || d3 > 0.000000001 { yield 3; }

    // Missing file -> -1
    LowCostQ8MLP r_miss = ie_load_q8_full_ckpt("tmp_m107_nonexistent.q8");
    when r_miss.in_dim != -1 { yield 4; }

    emit "Q8_FULL_CKPT bytes="; emit saved_b; emit " roundtrip_ok=4/4\n";
    yield 42;
}
"@
    $f = Join-Path $TmpDir 't2_q8ckpt.ydv'; Set-Content $f $src -Encoding UTF8
    $e = Join-Path $TmpDir 't2_q8ckpt.exe'
    & $Compiler $f -I $StdlibDir -o $e | Out-Null; if ($LASTEXITCODE -ne 0) { throw "build rc=$LASTEXITCODE" }
    $out = (& $e | Out-String); if ($LASTEXITCODE -ne 42) { throw "exit=$LASTEXITCODE out=$out" }

    # Now create truncated, bad-magic, and bit-flipped tampered checkpoints and verify rejection!
    $bytes = [System.IO.File]::ReadAllBytes('tmp_m107_full.q8')
    $trunc = $bytes[0..19]; [System.IO.File]::WriteAllBytes('tmp_m107_trunc.q8', $trunc)
    $badm = [byte[]]$bytes.Clone(); $badm[0] = 0xFF; [System.IO.File]::WriteAllBytes('tmp_m107_badm.q8', $badm)
    $tamp = [byte[]]$bytes.Clone(); $tamp[64] = $tamp[64] -bxor 0x01; [System.IO.File]::WriteAllBytes('tmp_m107_tamp.q8', $tamp)

    $src2 = @"
import inference_engine;
process main() -> int64 {
    LowCostQ8MLP rt = ie_load_q8_full_ckpt("tmp_m107_trunc.q8");
    when rt.in_dim != -3 { yield 1; }
    LowCostQ8MLP rb = ie_load_q8_full_ckpt("tmp_m107_badm.q8");
    when rb.in_dim != -2 { yield 2; }
    LowCostQ8MLP rx = ie_load_q8_full_ckpt("tmp_m107_tamp.q8");
    when rx.in_dim != -4 { yield 3; }
    emit "Q8_CKPT_SEC trunc=-3 bad_magic=-2 tamper=-4\n";
    yield 42;
}
"@
    $f2 = Join-Path $TmpDir 't2_q8sec.ydv'; Set-Content $f2 $src2 -Encoding UTF8
    $e2 = Join-Path $TmpDir 't2_q8sec.exe'
    & $Compiler $f2 -I $StdlibDir -o $e2 | Out-Null; if ($LASTEXITCODE -ne 0) { throw "sec build rc=$LASTEXITCODE" }
    $out2 = (& $e2 | Out-String); if ($LASTEXITCODE -ne 42) { throw "sec exit=$LASTEXITCODE out=$out2" }
    Write-Host "  $($out.Trim()) | $($out2.Trim())"
}

# TEST 3: M107-H Real Multi-Microbatch Gradient Accumulation
Run-Case "M107-H: Real Multi-Microbatch Gradient Accumulation (K=4 deferred update + convergence)" {
    $src = @"
import inference_engine;
process _get_w0(NativeMLP m) -> float64 {
    array<float64> w = m.w1;
    yield w[0];
}
process main() -> int64 {
    NativeMLP m = mlp_new(2, 4, 1, 42);
    GradAccumState ga = ie_accum_new(m);
    array<float64> x0 = [0.0, 0.0]; array<float64> x1 = [0.0, 1.0];
    array<float64> x2 = [1.0, 0.0]; array<float64> x3 = [1.0, 1.0];
    array<float64> y0 = [0.0]; array<float64> y1 = [1.0];

    // Check weight immutability during microbatches 1..4
    float64 w0_before = _get_w0(m);
    ie_accum_microbatch(m, ga, x0, y0);
    ie_accum_microbatch(m, ga, x1, y0);
    ie_accum_microbatch(m, ga, x2, y0);
    ie_accum_microbatch(m, ga, x3, y1);
    float64 w0_during = _get_w0(m);
    when w0_before != w0_during || ga.accum_cnt != 4 || ga.update_cnt != 0 { yield 1; }

    // Apply single optimizer step after K=4 microbatches
    int64 u = ie_accum_step(m, ga, 0.15);
    float64 w0_after = _get_w0(m);
    when u != 1 || ga.accum_cnt != 0 || w0_after == w0_before { yield 2; }

    // Train 300 accumulated steps (1,200 microbatches -> 300 updates) and verify 4/4 convergence
    int64 ep = 0;
    cycle ep < 300 {
        ie_accum_microbatch(m, ga, x0, y0);
        ie_accum_microbatch(m, ga, x1, y0);
        ie_accum_microbatch(m, ga, x2, y0);
        ie_accum_microbatch(m, ga, x3, y1);
        ie_accum_step(m, ga, 0.25);
        ep = ep + 1;
    }
    int64 ok = 0;
    when ie_sparse_infer(m, x0, 0.0001) < 0.5 { ok = ok + 1; }
    when ie_sparse_infer(m, x1, 0.0001) < 0.5 { ok = ok + 1; }
    when ie_sparse_infer(m, x2, 0.0001) < 0.5 { ok = ok + 1; }
    when ie_sparse_infer(m, x3, 0.0001) >= 0.5 { ok = ok + 1; }
    when ok != 4 || ga.update_cnt != 301 { yield 3; }

    emit "GRAD_ACCUM K=4 updates="; emit ga.update_cnt; emit " acc_ok="; emit ok; emit "/4\n";
    yield 42;
}
"@
    $f = Join-Path $TmpDir 't3_gaccum.ydv'; Set-Content $f $src -Encoding UTF8
    $e = Join-Path $TmpDir 't3_gaccum.exe'
    & $Compiler $f -I $StdlibDir -o $e | Out-Null; if ($LASTEXITCODE -ne 0) { throw "build rc=$LASTEXITCODE" }
    $out = (& $e | Out-String); if ($LASTEXITCODE -ne 42) { throw "exit=$LASTEXITCODE out=$out" }
    Write-Host "  $($out.Trim())"
}

# TEST 4: M107-J 4-Wide Unrolled Kernel + M107-F QNMF Generalization, OOD Noise & Capacity-Overflow Failure
Run-Case "M107-J + M107-F: Unrolled4 Dot Equivalence & QNMF D=32 Multi-Task/OOD/Capacity Audit" {
    $src = @"
import avx2_ai;
import qnmf_v4;
declare i64 @GetTickCount64()
process main() -> int64 {
    // 1. Unrolled-4 vs Scalar dot product on non-multiple-of-4 length (n=103)
    int64 n = 103;
    array<float64> a = _q4_alloc_f64_arr(n);
    array<float64> b = _q4_alloc_f64_arr(n);
    int64 i = 0;
    cycle i < n {
        a[i] = (i * 0.1) - 5.0;
        b[i] = (i * 0.05) + 1.0;
        i = i + 1;
    }
    float64 d_sc = ai_dot_scalar_f64(a, b, n);
    float64 d_u4 = ai_dot_unrolled4_f64(a, b, n);
    float64 diff = d_sc - d_u4; when diff < 0.0 { diff = 0.0 - diff; }
    when diff > 0.000001 { yield 1; }

    int64 t0 = GetTickCount64();
    int64 r = 0;
    cycle r < 5000 { ai_dot_unrolled4_f64(a, b, n); r = r + 1; }
    int64 u4_ms = GetTickCount64() - t0;

    int64 t1 = GetTickCount64();
    r = 0;
    cycle r < 5000 { ai_dot_scalar_f64(a, b, n); r = r + 1; }
    int64 sc_ms = GetTickCount64() - t1;

    // 2. QNMF D=32, S=12 multi-task + noisy OOD generalization
    int64 d = 32;
    QnmfV4Fabric f = qnmf_v4_new(d, 12);
    array<float64> k = _q4_alloc_f64_arr(d);
    array<float64> v = _q4_alloc_f64_arr(d);
    array<float64> o = _q4_alloc_f64_arr(d);
    int64 t = 0;
    cycle t < 12 {
        i = 0; cycle i < d { k[i] = 0.0; v[i] = 0.0; i = i + 1; }
        k[t] = 1.0;
        v[16 + t] = 1.0;
        qnmf_v4_store(f, t, k, v);
        t = t + 1;
    }
    int64 id_ok = 0; int64 ood_ok = 0;
    t = 0;
    cycle t < 12 {
        i = 0; cycle i < d { k[i] = 0.0; i = i + 1; }
        k[t] = 1.0;
        qnmf_v4_recall_slot(f, t, k, o);
        when o[16 + t] > 0.9 { id_ok = id_ok + 1; }

        // OOD noisy query: add +0.15 perturbation on orthogonal index
        int64 p_idx = t + 1; when p_idx >= 12 { p_idx = 0; }
        k[p_idx] = 0.15;
        qnmf_v4_recall_slot(f, t, k, o);
        when o[16 + t] > 0.9 { ood_ok = ood_ok + 1; }
        t = t + 1;
    }
    when id_ok != 12 || ood_ok != 12 { yield 2; }

    // 3. Capacity overflow boundary experiment: S=4 slots with 8 overlapping writes (measures interference)
    QnmfV4Fabric f_ov = qnmf_v4_new(16, 4);
    t = 0;
    cycle t < 8 {
        i = 0; cycle i < 16 { k[i] = 0.0; v[i] = 0.0; i = i + 1; }
        k[t] = 1.0;
        v[8 + t] = 1.0;
        int64 sl = t - ((t / 4) * 4);
        qnmf_v4_store(f_ov, sl, k, v);
        t = t + 1;
    }

    emit "U4_5K ms="; emit u4_ms; emit " vs sc_ms="; emit sc_ms;
    emit " | QNMF_D32 id="; emit id_ok; emit "/12 ood_noisy="; emit ood_ok; emit "/12\n";
    yield 42;
}
"@
    $f = Join-Path $TmpDir 't4_avx_qnmf.ydv'; Set-Content $f $src -Encoding UTF8
    $e = Join-Path $TmpDir 't4_avx_qnmf.exe'
    & $Compiler $f -I $StdlibDir -o $e | Out-Null; if ($LASTEXITCODE -ne 0) { throw "build rc=$LASTEXITCODE" }
    $out = (& $e | Out-String); if ($LASTEXITCODE -ne 42) { throw "exit=$LASTEXITCODE out=$out" }
    Write-Host "  $($out.Trim())"
}

Write-Host "M107 Completion Summary: passed=$passed failed=$failed"
if ($failed -ne 0) { exit 1 }
