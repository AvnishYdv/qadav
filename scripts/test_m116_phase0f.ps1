$ErrorActionPreference = 'Stop'
$Root = (Get-Item $PSScriptRoot).Parent.FullName
Set-Location $Root

$Compiler = Join-Path $Root 'bin\qyn_native.exe'
$StdlibDir = Join-Path $Root 'stdlib'
$TmpDir = Join-Path $Root 'tmp_m116_phase0f'
if (Test-Path $TmpDir) { Remove-Item $TmpDir -Recurse -Force }
New-Item -ItemType Directory -Force -Path $TmpDir | Out-Null

function Invoke-Ydv {
    param(
        [string]$Name,
        [string]$Source
    )
    $ydvPath = Join-Path $TmpDir "$Name.ydv"
    $exePath = Join-Path $TmpDir "$Name.exe"
    Set-Content -Path $ydvPath -Value $Source -Encoding UTF8
    $buildOut = & $Compiler $ydvPath -I $StdlibDir --ir-backend -o $exePath 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "Compile failed for $Name (rc=$LASTEXITCODE): $buildOut"
    }
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $runOut = & $exePath 2>&1
    $rc = $LASTEXITCODE
    $sw.Stop()
    if ($rc -ne 0) {
        throw "Execution failed for $Name (rc=$rc): $runOut"
    }
    return [PSCustomObject]@{
        Output = ($runOut | Out-String)
        ElapsedMs = $sw.ElapsedMilliseconds
        ExitCode = $rc
    }
}

function Get-Stats {
    param([double[]]$Values)
    $n = $Values.Count
    if ($n -eq 0) { return [PSCustomObject]@{ Mean = 0.0; Std = 0.0; CI95 = 0.0 } }
    $sum = 0.0
    foreach ($v in $Values) { $sum += $v }
    $mean = $sum / $n
    $ss = 0.0
    foreach ($v in $Values) { $ss += ($v - $mean) * ($v - $mean) }
    $std = if ($n -gt 1) { [Math]::Sqrt($ss / ($n - 1)) } else { 0.0 }
    # t_0.975,df=4 = 2.776445
    $tCrit = if ($n -eq 5) { 2.776445 } else { 1.96 }
    $ci95 = $tCrit * ($std / [Math]::Sqrt($n))
    return [PSCustomObject]@{
        Mean = $mean
        Std = $std
        CI95 = $ci95
    }
}

function Get-CohensD {
    param([double[]]$A, [double[]]$B)
    $sa = Get-Stats $A
    $sb = Get-Stats $B
    $pooled = [Math]::Sqrt((($sa.Std * $sa.Std) + ($sb.Std * $sb.Std)) / 2.0)
    if ($pooled -lt 1e-12) { return 0.0 }
    return ($sa.Mean - $sb.Mean) / $pooled
}

Write-Host "================================================================"
Write-Host "QADAV M116 PHASE 0F: RESEARCH QA, GRADIENT CHECKS & BASELINES"
Write-Host "================================================================"

# ----------------------------------------------------------------
# PART A: Learning & Gradient Verification
# ----------------------------------------------------------------
$ckpt1 = (Join-Path $TmpDir 'xor_ckpt1.bin').Replace('\', '\\')
$ckpt2 = (Join-Path $TmpDir 'xor_ckpt2.bin').Replace('\', '\\')

$partASrc = @"
import inference_engine;
import qnmf_v4;

process _abs_f(float64 x) -> float64 {
    when x < 0.0 { yield 0.0 - x; }
    yield x;
}

process _mlp_mse(NativeMLP m, array<float64> x, array<float64> target) -> float64 {
    mlp_forward(m, x);
    array<float64> yp = m.y_pred;
    float64 loss = 0.0;
    int64 k = 0;
    cycle k < m.out_dim {
        float64 err = yp[k] - target[k];
        loss = loss + (0.5 * err * err);
        k = k + 1;
    }
    yield loss;
}

process run_a1() -> int64 {
    // A1: NativeMLP 4-group central finite-difference check (w1, b1, w2, b2)
    NativeMLP mfd = mlp_new(3, 4, 2, 101);
    array<float64> xfd = [0.7, -0.4, 0.9];
    array<float64> yfd = [0.6, -0.3];
    array<float64> b1_fd = mfd.b1;
    int64 bi = 0;
    cycle bi < mfd.hid_dim { b1_fd[bi] = 0.35 + (bi * 0.05); bi = bi + 1; }

    GradAccumState gfd = ie_accum_new(mfd);
    ie_accum_microbatch(mfd, gfd, xfd, yfd);

    float64 eps = 0.00001;
    float64 max_ew1 = 0.0;
    float64 max_eb1 = 0.0;
    float64 max_ew2 = 0.0;
    float64 max_eb2 = 0.0;

    array<float64> w1 = mfd.w1;
    array<float64> dw1 = gfd.dw1;
    int64 n1 = mfd.in_dim * mfd.hid_dim;
    int64 i = 0;
    cycle i < n1 {
        float64 orig = w1[i];
        w1[i] = orig + eps; float64 lp = _mlp_mse(mfd, xfd, yfd);
        w1[i] = orig - eps; float64 lm = _mlp_mse(mfd, xfd, yfd);
        w1[i] = orig;
        float64 err = _abs_f(((lp - lm) / (2.0 * eps)) - dw1[i]);
        when err > max_ew1 { max_ew1 = err; }
        i = i + 1;
    }

    array<float64> db1 = gfd.db1;
    i = 0;
    cycle i < mfd.hid_dim {
        float64 orig = b1_fd[i];
        b1_fd[i] = orig + eps; float64 lp = _mlp_mse(mfd, xfd, yfd);
        b1_fd[i] = orig - eps; float64 lm = _mlp_mse(mfd, xfd, yfd);
        b1_fd[i] = orig;
        float64 err = _abs_f(((lp - lm) / (2.0 * eps)) - db1[i]);
        when err > max_eb1 { max_eb1 = err; }
        i = i + 1;
    }

    array<float64> w2 = mfd.w2;
    array<float64> dw2 = gfd.dw2;
    int64 n2 = mfd.hid_dim * mfd.out_dim;
    i = 0;
    cycle i < n2 {
        float64 orig = w2[i];
        w2[i] = orig + eps; float64 lp = _mlp_mse(mfd, xfd, yfd);
        w2[i] = orig - eps; float64 lm = _mlp_mse(mfd, xfd, yfd);
        w2[i] = orig;
        float64 err = _abs_f(((lp - lm) / (2.0 * eps)) - dw2[i]);
        when err > max_ew2 { max_ew2 = err; }
        i = i + 1;
    }

    array<float64> b2 = mfd.b2;
    array<float64> db2 = gfd.db2;
    i = 0;
    cycle i < mfd.out_dim {
        float64 orig = b2[i];
        b2[i] = orig + eps; float64 lp = _mlp_mse(mfd, xfd, yfd);
        b2[i] = orig - eps; float64 lm = _mlp_mse(mfd, xfd, yfd);
        b2[i] = orig;
        float64 err = _abs_f(((lp - lm) / (2.0 * eps)) - db2[i]);
        when err > max_eb2 { max_eb2 = err; }
        i = i + 1;
    }

    int64 ew1_e9 = max_ew1 * 1000000000.0;
    int64 eb1_e9 = max_eb1 * 1000000000.0;
    int64 ew2_e9 = max_ew2 * 1000000000.0;
    int64 eb2_e9 = max_eb2 * 1000000000.0;
    emit "PARTA_FD ew1_e9="; emit ew1_e9; emit " eb1_e9="; emit eb1_e9;
    emit " ew2_e9="; emit ew2_e9; emit " eb2_e9="; emit eb2_e9; emit "\n";
    yield 0;
}

process run_a2() -> int64 {
    // A2: GradAccumState (K=1) vs mlp_train_step
    NativeMLP ma = mlp_new(2, 4, 1, 101);
    NativeMLP mb = mlp_new(2, 4, 1, 101);
    array<float64> xa = [0.8, -0.5];
    array<float64> ya = [1.0];
    mlp_train_step(ma, xa, ya, 0.1);
    GradAccumState gab = ie_accum_new(mb);
    ie_accum_microbatch(mb, gab, xa, ya);
    ie_accum_step(mb, gab, 0.1);

    float64 max_k1_diff = 0.0;
    int64 i = 0;
    cycle i < 8 {
        float64 d1 = _abs_f(ma.w1[i] - mb.w1[i]);
        when d1 > max_k1_diff { max_k1_diff = d1; }
        i = i + 1;
    }
    i = 0;
    cycle i < 4 {
        float64 d2 = _abs_f(ma.b1[i] - mb.b1[i]);
        when d2 > max_k1_diff { max_k1_diff = d2; }
        float64 d3 = _abs_f(ma.w2[i] - mb.w2[i]);
        when d3 > max_k1_diff { max_k1_diff = d3; }
        i = i + 1;
    }
    float64 d4 = _abs_f(ma.b2[0] - mb.b2[0]);
    when d4 > max_k1_diff { max_k1_diff = d4; }
    int64 k1_e12 = max_k1_diff * 1000000000000.0;
    emit "PARTA_ACCUM k1_diff_e12="; emit k1_e12; emit "\n";
    yield 0;
}

process run_a3_a4() -> int64 {
    // A3: XOR convergence + A4: Checkpoint save/load reproducibility
    NativeMLP mxor = mlp_new(2, 6, 1, 101);
    array<float64> x00 = [0.0, 0.0]; array<float64> t00 = [0.0];
    array<float64> x01 = [0.0, 1.0]; array<float64> t01 = [1.0];
    array<float64> x10 = [1.0, 0.0]; array<float64> t10 = [1.0];
    array<float64> x11 = [1.0, 1.0]; array<float64> t11 = [0.0];

    float64 loss_before = (_mlp_mse(mxor, x00, t00) + _mlp_mse(mxor, x01, t01) + _mlp_mse(mxor, x10, t10) + _mlp_mse(mxor, x11, t11)) / 4.0;
    int64 ep = 0;
    cycle ep < 600 {
        mlp_train_step(mxor, x00, t00, 0.15);
        mlp_train_step(mxor, x01, t01, 0.15);
        mlp_train_step(mxor, x10, t10, 0.15);
        mlp_train_step(mxor, x11, t11, 0.15);
        ep = ep + 1;
    }
    float64 loss_after = (_mlp_mse(mxor, x00, t00) + _mlp_mse(mxor, x01, t01) + _mlp_mse(mxor, x10, t10) + _mlp_mse(mxor, x11, t11)) / 4.0;

    int64 xor_ok = 0;
    mlp_forward(mxor, x00); when mxor.y_pred[0] < 0.5 { xor_ok = xor_ok + 1; }
    mlp_forward(mxor, x01); when mxor.y_pred[0] >= 0.5 { xor_ok = xor_ok + 1; }
    mlp_forward(mxor, x10); when mxor.y_pred[0] >= 0.5 { xor_ok = xor_ok + 1; }
    mlp_forward(mxor, x11); when mxor.y_pred[0] < 0.5 { xor_ok = xor_ok + 1; }

    int64 s1 = mlp_save_checkpoint(mxor, "$ckpt1");
    NativeMLP mload = mlp_new(2, 6, 1, 999);
    int64 l1 = mlp_load_checkpoint(mload, "$ckpt1");
    int64 s2 = mlp_save_checkpoint(mload, "$ckpt2");

    float64 ckpt_pred_diff = 0.0;
    mlp_forward(mxor, x00); float64 p0a = mxor.y_pred[0]; mlp_forward(mload, x00); float64 p0b = mload.y_pred[0];
    when _abs_f(p0a - p0b) > ckpt_pred_diff { ckpt_pred_diff = _abs_f(p0a - p0b); }
    mlp_forward(mxor, x01); float64 p1a = mxor.y_pred[0]; mlp_forward(mload, x01); float64 p1b = mload.y_pred[0];
    when _abs_f(p1a - p1b) > ckpt_pred_diff { ckpt_pred_diff = _abs_f(p1a - p1b); }
    mlp_forward(mxor, x10); float64 p2a = mxor.y_pred[0]; mlp_forward(mload, x10); float64 p2b = mload.y_pred[0];
    when _abs_f(p2a - p2b) > ckpt_pred_diff { ckpt_pred_diff = _abs_f(p2a - p2b); }
    mlp_forward(mxor, x11); float64 p3a = mxor.y_pred[0]; mlp_forward(mload, x11); float64 p3b = mload.y_pred[0];
    when _abs_f(p3a - p3b) > ckpt_pred_diff { ckpt_pred_diff = _abs_f(p3a - p3b); }

    int64 lb_e6 = loss_before * 1000000.0;
    int64 la_e6 = loss_after * 1000000.0;
    int64 cd_e9 = ckpt_pred_diff * 1000000000.0;
    emit "PARTA_XOR loss_b_e6="; emit lb_e6; emit " loss_a_e6="; emit la_e6;
    emit " acc="; emit xor_ok; emit "/4\n";
    emit "PARTA_CKPT s1="; emit s1; emit " l1="; emit l1; emit " s2="; emit s2;
    emit " pred_diff_e9="; emit cd_e9; emit "\n";
    yield 0;
}

process run_a5() -> int64 {
    // A5: QnmfV4Fabric iterative qnmf_v4_delta_update
    int64 D = 16;
    int64 N = 8;
    QnmfV4Fabric qf = qnmf_v4_new(D, 1);
    array<float64> keys = _q4_alloc_f64_arr(N * D);
    array<float64> vals = _q4_alloc_f64_arr(N * D);
    array<float64> qk = _q4_alloc_f64_arr(D);
    array<float64> tv = _q4_alloc_f64_arr(D);
    array<float64> rec = _q4_alloc_f64_arr(D);

    int64 rng = 101;
    int64 p = 0;
    cycle p < N {
        int64 d = 0;
        cycle d < D {
            rng = ((rng * 1103515245) + 12345) & 2147483647;
            keys[(p * D) + d] = (((rng - 1073741824) * 1.0) / 1073741824.0);
            rng = ((rng * 1103515245) + 12345) & 2147483647;
            vals[(p * D) + d] = (((rng - 1073741824) * 1.0) / 1073741824.0);
            d = d + 1;
        }
        p = p + 1;
    }

    float64 mse_before = 0.0;
    int64 acc_before = 0;
    p = 0;
    cycle p < N {
        int64 d = 0;
        cycle d < D {
            rng = ((rng * 1103515245) + 12345) & 2147483647;
            float64 noise = (((rng - 1073741824) * 1.0) / 1073741824.0) * 0.10;
            qk[d] = keys[(p * D) + d] + noise;
            d = d + 1;
        }
        qnmf_v4_recall_slot(qf, 0, qk, rec);
        d = 0;
        cycle d < D {
            float64 diff = rec[d] - vals[(p * D) + d];
            mse_before = mse_before + (diff * diff);
            d = d + 1;
        }
        int64 hit = qnmf_v4_query_best(qf, qk, vals, N, 0.1, 0.0);
        when hit == p { acc_before = acc_before + 1; }
        p = p + 1;
    }
    mse_before = mse_before / ((N * D) * 1.0);

    int64 it = 0;
    cycle it < 20 {
        p = 0;
        cycle p < N {
            int64 d = 0;
            cycle d < D { qk[d] = keys[(p * D) + d]; tv[d] = vals[(p * D) + d]; d = d + 1; }
            qnmf_v4_delta_update(qf, 0, qk, tv, 0.5);
            p = p + 1;
        }
        it = it + 1;
    }

    float64 mse_after = 0.0;
    int64 acc_after = 0;
    p = 0;
    cycle p < N {
        int64 d = 0;
        cycle d < D {
            rng = ((rng * 1103515245) + 12345) & 2147483647;
            float64 noise = (((rng - 1073741824) * 1.0) / 1073741824.0) * 0.10;
            qk[d] = keys[(p * D) + d] + noise;
            d = d + 1;
        }
        qnmf_v4_recall_slot(qf, 0, qk, rec);
        d = 0;
        cycle d < D {
            float64 diff = rec[d] - vals[(p * D) + d];
            mse_after = mse_after + (diff * diff);
            d = d + 1;
        }
        int64 hit = qnmf_v4_query_best(qf, qk, vals, N, 0.1, 0.0);
        when hit == p { acc_after = acc_after + 1; }
        p = p + 1;
    }
    mse_after = mse_after / ((N * D) * 1.0);

    int64 qmb_e6 = mse_before * 1000000.0;
    int64 qma_e6 = mse_after * 1000000.0;
    emit "PARTA_QNMF_DELTA mse_b_e6="; emit qmb_e6; emit " mse_a_e6="; emit qma_e6;
    emit " acc_b="; emit acc_before; emit "/8 acc_a="; emit acc_after; emit "/8\n";
    yield 0;
}

process main() -> int64 {
    run_a1();
    run_a2();
    run_a3_a4();
    run_a5();
    yield 0;
}
"@

$resA = Invoke-Ydv -Name "partA" -Source $partASrc
Write-Host $resA.Output.Trim()
$h1 = (Get-FileHash -Algorithm SHA256 -Path (Join-Path $TmpDir 'xor_ckpt1.bin')).Hash
$h2 = (Get-FileHash -Algorithm SHA256 -Path (Join-Path $TmpDir 'xor_ckpt2.bin')).Hash
Write-Host "PARTA_CKPT_SHA256 ckpt1=$h1"
Write-Host "PARTA_CKPT_SHA256 ckpt2=$h2 match=$($h1 -eq $h2)"

# ----------------------------------------------------------------
# PART B (Exp 1, 2, 3): Associative Recall, Multi-Hop Compositional, Long-Context
# ----------------------------------------------------------------
$partB123Src = @"
import qnmf_cognition;

process _exp_approx(float64 x) -> float64 {
    float64 xc = x;
    when xc > 20.0 { xc = 20.0; }
    when xc < (0.0 - 20.0) { xc = 0.0 - 20.0; }
    // (1 + x/256)^256 via 8 squarings
    float64 y = 1.0 + (xc / 256.0);
    int64 i = 0;
    cycle i < 8 { y = y * y; i = i + 1; }
    yield y;
}

process _norm_vec(array<float64> v, int64 off, int64 d) -> int64 {
    float64 n2 = 0.0;
    int64 i = 0;
    cycle i < d { float64 x = v[off + i]; n2 = n2 + (x * x); i = i + 1; }
    when n2 <= 0.000000001 { yield 0; }
    float64 g = 0.5 * (1.0 + n2);
    int64 it = 0;
    cycle it < 12 { g = 0.5 * (g + (n2 / g)); it = it + 1; }
    i = 0;
    cycle i < d { v[off + i] = v[off + i] / g; i = i + 1; }
    yield 0;
}

process _best_match(array<float64> pred, array<float64> cand_flat, int64 n_cand, int64 d) -> int64 {
    array<float64> cbuf = _q4_alloc_f64_arr(d);
    int64 best_i = 0;
    float64 best_sim = 0.0 - 2.0;
    int64 i = 0;
    cycle i < n_cand {
        int64 k = 0;
        cycle k < d { cbuf[k] = cand_flat[(i * d) + k]; k = k + 1; }
        float64 sim = qnmf_v4_cosine(pred, cbuf, d);
        when sim > best_sim { best_sim = sim; best_i = i; }
        i = i + 1;
    }
    yield best_i;
}

// Diagonal SSM (D=16, N=32 => 1072 params)
record DiagSSM {
    dim     = int64;
    n_state = int64;
    A       = array<float64>;
    B       = array<float64>;
    C       = array<float64>;
    b_out   = array<float64>;
    h       = array<float64>;
    y       = array<float64>;
}

process ssm_new(int64 d, int64 ns, float64 a_init, int64 seed) -> DiagSSM {
    array<float64> A = _q4_alloc_f64_arr(ns);
    array<float64> B = _q4_alloc_f64_arr(d * ns);
    array<float64> C = _q4_alloc_f64_arr(ns * d);
    array<float64> bo = _q4_alloc_f64_arr(d);
    array<float64> h = _q4_alloc_f64_arr(ns);
    array<float64> y = _q4_alloc_f64_arr(d);
    int64 rng = seed;
    int64 i = 0;
    cycle i < ns { A[i] = a_init; i = i + 1; }
    i = 0;
    cycle i < (d * ns) {
        rng = ((rng * 1103515245) + 12345) & 2147483647;
        B[i] = (((rng - 1073741824) * 1.0) / 1073741824.0) * 0.25;
        rng = ((rng * 1103515245) + 12345) & 2147483647;
        C[i] = (((rng - 1073741824) * 1.0) / 1073741824.0) * 0.25;
        i = i + 1;
    }
    yield record_init DiagSSM { dim = d, n_state = ns, A = A, B = B, C = C, b_out = bo, h = h, y = y };
}

process ssm_reset(DiagSSM s) -> int64 {
    array<float64> h = s.h;
    int64 i = 0;
    cycle i < s.n_state { h[i] = 0.0; i = i + 1; }
    yield 0;
}

process ssm_step(DiagSSM s, array<float64> x) -> int64 {
    array<float64> A = s.A; array<float64> B = s.B; array<float64> C = s.C;
    array<float64> bo = s.b_out; array<float64> h = s.h; array<float64> y = s.y;
    int64 j = 0;
    cycle j < s.n_state {
        float64 acc = A[j] * h[j];
        int64 i = 0;
        cycle i < s.dim { acc = acc + (x[i] * B[(i * s.n_state) + j]); i = i + 1; }
        h[j] = acc;
        j = j + 1;
    }
    int64 k = 0;
    cycle k < s.dim {
        float64 out = bo[k];
        j = 0;
        cycle j < s.n_state { out = out + (h[j] * C[(j * s.dim) + k]); j = j + 1; }
        y[k] = out;
        k = k + 1;
    }
    yield 0;
}

process ssm_train_step(DiagSSM s, array<float64> x, array<float64> target, float64 lr) -> float64 {
    ssm_reset(s);
    ssm_step(s, x);
    array<float64> B = s.B; array<float64> C = s.C;
    array<float64> bo = s.b_out; array<float64> h = s.h; array<float64> y = s.y;
    array<float64> dy = _q4_alloc_f64_arr(s.dim);
    array<float64> dh = _q4_alloc_f64_arr(s.n_state);
    float64 loss = 0.0;
    int64 k = 0;
    cycle k < s.dim {
        float64 err = y[k] - target[k];
        loss = loss + (0.5 * err * err);
        dy[k] = err;
        k = k + 1;
    }
    int64 j = 0;
    cycle j < s.n_state {
        float64 g = 0.0;
        k = 0;
        cycle k < s.dim {
            g = g + (dy[k] * C[(j * s.dim) + k]);
            C[(j * s.dim) + k] = C[(j * s.dim) + k] - (lr * dy[k] * h[j]);
            k = k + 1;
        }
        dh[j] = g;
        j = j + 1;
    }
    k = 0;
    cycle k < s.dim { bo[k] = bo[k] - (lr * dy[k]); k = k + 1; }
    j = 0;
    cycle j < s.n_state {
        int64 i = 0;
        cycle i < s.dim {
            B[(i * s.n_state) + j] = B[(i * s.n_state) + j] - (lr * dh[j] * x[i]);
            i = i + 1;
        }
        j = j + 1;
    }
    yield loss;
}

// 1-Head Attention (D=16 => 4 * 16 * 16 = 1024 params)
record Attn1Head {
    dim = int64;
    Wq  = array<float64>;
    Wk  = array<float64>;
    Wv  = array<float64>;
    Wo  = array<float64>;
    out = array<float64>;
}

process attn_new(int64 d, int64 seed) -> Attn1Head {
    array<float64> wq = _q4_alloc_f64_arr(d * d);
    array<float64> wk = _q4_alloc_f64_arr(d * d);
    array<float64> wv = _q4_alloc_f64_arr(d * d);
    array<float64> wo = _q4_alloc_f64_arr(d * d);
    array<float64> out = _q4_alloc_f64_arr(d);
    int64 rng = seed;
    int64 r = 0;
    cycle r < d {
        int64 c = 0;
        cycle c < d {
            float64 eye = 0.0;
            when r == c { eye = 1.0; }
            rng = ((rng * 1103515245) + 12345) & 2147483647;
            float64 j1 = (((rng - 1073741824) * 1.0) / 1073741824.0) * 0.02;
            wq[(r * d) + c] = eye + j1;
            wk[(r * d) + c] = eye - j1;
            wv[(r * d) + c] = eye;
            wo[(r * d) + c] = eye;
            c = c + 1;
        }
        r = r + 1;
    }
    yield record_init Attn1Head { dim = d, Wq = wq, Wk = wk, Wv = wv, Wo = wo, out = out };
}

process attn_forward(Attn1Head a, array<float64> qx, array<float64> K_ctx, array<float64> V_ctx, int64 n_ctx) -> int64 {
    int64 d = a.dim;
    array<float64> q = _q4_alloc_f64_arr(d);
    array<float64> scores = _q4_alloc_f64_arr(n_ctx);
    array<float64> vmix = _q4_alloc_f64_arr(d);
    array<float64> Wq = a.Wq; array<float64> Wk = a.Wk; array<float64> Wv = a.Wv; array<float64> Wo = a.Wo;
    int64 c = 0;
    cycle c < d {
        float64 s = 0.0;
        int64 r = 0;
        cycle r < d { s = s + (qx[r] * Wq[(r * d) + c]); r = r + 1; }
        q[c] = s;
        c = c + 1;
    }
    float64 max_sc = 0.0 - 1000000.0;
    int64 t = 0;
    cycle t < n_ctx {
        float64 dot = 0.0;
        c = 0;
        cycle c < d {
            float64 kc = 0.0;
            int64 r = 0;
            cycle r < d { kc = kc + (K_ctx[(t * d) + r] * Wk[(r * d) + c]); r = r + 1; }
            dot = dot + (q[c] * kc);
            c = c + 1;
        }
        // scale for unit-norm keys (equivalent to ||q||=||k||=sqrt(d) with 1/sqrt(d) scaling)
        float64 sc = dot * 16.0;
        scores[t] = sc;
        when sc > max_sc { max_sc = sc; }
        t = t + 1;
    }
    float64 sum_e = 0.0;
    t = 0;
    cycle t < n_ctx {
        float64 e = _exp_approx(scores[t] - max_sc);
        scores[t] = e;
        sum_e = sum_e + e;
        t = t + 1;
    }
    t = 0;
    cycle t < n_ctx {
        float64 w = scores[t] / sum_e;
        c = 0;
        cycle c < d {
            float64 vc = 0.0;
            int64 r = 0;
            cycle r < d { vc = vc + (V_ctx[(t * d) + r] * Wv[(r * d) + c]); r = r + 1; }
            vmix[c] = vmix[c] + (w * vc);
            c = c + 1;
        }
        t = t + 1;
    }
    array<float64> out = a.out;
    c = 0;
    cycle c < d {
        float64 o = 0.0;
        int64 r = 0;
        cycle r < d { o = o + (vmix[r] * Wo[(r * d) + c]); r = r + 1; }
        out[c] = o;
        c = c + 1;
    }
    yield 0;
}

process run_exp1(int64 seed) -> int64 {
    int64 D = 16;
    int64 N = 16;
    array<float64> keys = _q4_alloc_f64_arr(N * D);
    array<float64> vals = _q4_alloc_f64_arr(N * D);
    int64 rng = seed;
    int64 p = 0;
    cycle p < N {
        int64 d = 0;
        cycle d < D {
            rng = ((rng * 1103515245) + 12345) & 2147483647;
            keys[(p * D) + d] = (((rng - 1073741824) * 1.0) / 1073741824.0);
            rng = ((rng * 1103515245) + 12345) & 2147483647;
            vals[(p * D) + d] = (((rng - 1073741824) * 1.0) / 1073741824.0);
            d = d + 1;
        }
        _norm_vec(keys, p * D, D);
        _norm_vec(vals, p * D, D);
        p = p + 1;
    }

    QnmfV4Fabric qf = qnmf_v4_new(D, 4);
    NativeMLP mlp = mlp_new(D, 32, D, seed);
    DiagSSM ssm = ssm_new(D, 32, 0.0, seed);
    Attn1Head attn = attn_new(D, seed);

    array<float64> kv = _q4_alloc_f64_arr(D);
    array<float64> vv = _q4_alloc_f64_arr(D);
    p = 0;
    cycle p < N {
        int64 d = 0;
        cycle d < D { kv[d] = keys[(p * D) + d]; vv[d] = vals[(p * D) + d]; d = d + 1; }
        int64 sl = qnmf_v4_select_slot(qf);
        qnmf_v4_store(qf, sl, kv, vv);
        p = p + 1;
    }
    int64 ep = 0;
    cycle ep < 100 {
        p = 0;
        cycle p < N {
            int64 d = 0;
            cycle d < D { kv[d] = keys[(p * D) + d]; vv[d] = vals[(p * D) + d]; d = d + 1; }
            mlp_train_step(mlp, kv, vv, 0.08);
            ssm_train_step(ssm, kv, vv, 0.08);
            p = p + 1;
        }
        ep = ep + 1;
    }

    int64 q_ok = 0; int64 m_ok = 0; int64 s_ok = 0; int64 a_ok = 0;
    p = 0;
    cycle p < N {
        int64 d = 0;
        cycle d < D {
            rng = ((rng * 1103515245) + 12345) & 2147483647;
            float64 noise = (((rng - 1073741824) * 1.0) / 1073741824.0) * 0.12;
            kv[d] = keys[(p * D) + d] + noise;
            d = d + 1;
        }
        when qnmf_v4_query_best(qf, kv, vals, N, 0.1, 0.0) == p { q_ok = q_ok + 1; }
        mlp_forward(mlp, kv);
        when _best_match(mlp.y_pred, vals, N, D) == p { m_ok = m_ok + 1; }
        ssm_reset(ssm); ssm_step(ssm, kv);
        when _best_match(ssm.y, vals, N, D) == p { s_ok = s_ok + 1; }
        attn_forward(attn, kv, keys, vals, N);
        when _best_match(attn.out, vals, N, D) == p { a_ok = a_ok + 1; }
        p = p + 1;
    }
    emit "EXP1 seed="; emit seed; emit " qnmf="; emit q_ok; emit " mlp="; emit m_ok;
    emit " ssm="; emit s_ok; emit " attn="; emit a_ok; emit "\n";
    yield 0;
}

process run_exp2(int64 seed) -> int64 {
    int64 D = 16;
    int64 N = 8;
    array<float64> X = _q4_alloc_f64_arr(N * D);
    array<float64> M = _q4_alloc_f64_arr(N * D);
    array<float64> Y = _q4_alloc_f64_arr(N * D);
    array<float64> Z = _q4_alloc_f64_arr(N * D);
    int64 rng = seed + 17;
    int64 p = 0;
    cycle p < N {
        int64 d = 0;
        cycle d < D {
            rng = ((rng * 1103515245) + 12345) & 2147483647; X[(p * D) + d] = (((rng - 1073741824) * 1.0) / 1073741824.0);
            rng = ((rng * 1103515245) + 12345) & 2147483647; M[(p * D) + d] = (((rng - 1073741824) * 1.0) / 1073741824.0);
            rng = ((rng * 1103515245) + 12345) & 2147483647; Y[(p * D) + d] = (((rng - 1073741824) * 1.0) / 1073741824.0);
            rng = ((rng * 1103515245) + 12345) & 2147483647; Z[(p * D) + d] = (((rng - 1073741824) * 1.0) / 1073741824.0);
            d = d + 1;
        }
        _norm_vec(X, p * D, D); _norm_vec(M, p * D, D); _norm_vec(Y, p * D, D); _norm_vec(Z, p * D, D);
        p = p + 1;
    }

    QnmfV4Fabric qf = qnmf_v4_new(D, 4);
    NativeMLP mlp = mlp_new(D, 32, D, seed);
    DiagSSM ssm = ssm_new(D, 32, 0.0, seed);
    Attn1Head attn = attn_new(D, seed);

    // Build 24 1-hop KV pairs for Attention context
    array<float64> K24 = _q4_alloc_f64_arr(24 * D);
    array<float64> V24 = _q4_alloc_f64_arr(24 * D);
    array<float64> kv = _q4_alloc_f64_arr(D);
    array<float64> vv = _q4_alloc_f64_arr(D);
    p = 0;
    cycle p < N {
        int64 d = 0;
        cycle d < D { kv[d] = X[(p * D) + d]; vv[d] = M[(p * D) + d]; K24[(p * D) + d] = kv[d]; V24[(p * D) + d] = vv[d]; d = d + 1; }
        qnmf_v4_store(qf, 0, kv, vv);
        d = 0;
        cycle d < D { kv[d] = M[(p * D) + d]; vv[d] = Y[(p * D) + d]; K24[((N + p) * D) + d] = kv[d]; V24[((N + p) * D) + d] = vv[d]; d = d + 1; }
        qnmf_v4_store(qf, 1, kv, vv);
        d = 0;
        cycle d < D { kv[d] = Y[(p * D) + d]; vv[d] = Z[(p * D) + d]; K24[((2 * N + p) * D) + d] = kv[d]; V24[((2 * N + p) * D) + d] = vv[d]; d = d + 1; }
        qnmf_v4_store(qf, 2, kv, vv);
        p = p + 1;
    }
    // Compose 2-hop macro skills into slot 3 via skill_compose_macro
    p = 0;
    cycle p < N {
        int64 d = 0;
        cycle d < D { kv[d] = X[(p * D) + d]; d = d + 1; }
        skill_compose_macro(qf, 0, 1, kv, 3);
        p = p + 1;
    }
    int64 ep = 0;
    cycle ep < 100 {
        p = 0;
        cycle p < 24 {
            int64 d = 0;
            cycle d < D { kv[d] = K24[(p * D) + d]; vv[d] = V24[(p * D) + d]; d = d + 1; }
            mlp_train_step(mlp, kv, vv, 0.08);
            ssm_train_step(ssm, kv, vv, 0.08);
            p = p + 1;
        }
        ep = ep + 1;
    }

    int64 q2 = 0; int64 q3 = 0;
    int64 m2 = 0; int64 m3 = 0;
    int64 s2 = 0; int64 s3 = 0;
    int64 a2 = 0; int64 a3 = 0;
    array<float64> h1 = _q4_alloc_f64_arr(D);
    array<float64> h2 = _q4_alloc_f64_arr(D);
    array<float64> h3 = _q4_alloc_f64_arr(D);

    p = 0;
    cycle p < N {
        int64 d = 0;
        cycle d < D { kv[d] = X[(p * D) + d]; d = d + 1; }
        // QNMF 2-hop (macro slot 3) & 3-hop (slot0 -> slot1 -> slot2)
        qnmf_v4_recall_slot(qf, 3, kv, h2);
        when _best_match(h2, Y, N, D) == p { q2 = q2 + 1; }
        qnmf_v4_recall_slot(qf, 0, kv, h1);
        qnmf_v4_recall_slot(qf, 1, h1, h2);
        qnmf_v4_recall_slot(qf, 2, h2, h3);
        when _best_match(h3, Z, N, D) == p { q3 = q3 + 1; }

        // MLP 2-hop & 3-hop
        mlp_forward(mlp, kv);
        d = 0; cycle d < D { h1[d] = mlp.y_pred[d]; d = d + 1; }
        mlp_forward(mlp, h1);
        when _best_match(mlp.y_pred, Y, N, D) == p { m2 = m2 + 1; }
        d = 0; cycle d < D { h2[d] = mlp.y_pred[d]; d = d + 1; }
        mlp_forward(mlp, h2);
        when _best_match(mlp.y_pred, Z, N, D) == p { m3 = m3 + 1; }

        // SSM 2-hop & 3-hop
        ssm_reset(ssm); ssm_step(ssm, kv);
        d = 0; cycle d < D { h1[d] = ssm.y[d]; d = d + 1; }
        ssm_reset(ssm); ssm_step(ssm, h1);
        when _best_match(ssm.y, Y, N, D) == p { s2 = s2 + 1; }
        d = 0; cycle d < D { h2[d] = ssm.y[d]; d = d + 1; }
        ssm_reset(ssm); ssm_step(ssm, h2);
        when _best_match(ssm.y, Z, N, D) == p { s3 = s3 + 1; }

        // Attention 2-hop & 3-hop
        attn_forward(attn, kv, K24, V24, 24);
        d = 0; cycle d < D { h1[d] = attn.out[d]; d = d + 1; }
        attn_forward(attn, h1, K24, V24, 24);
        when _best_match(attn.out, Y, N, D) == p { a2 = a2 + 1; }
        d = 0; cycle d < D { h2[d] = attn.out[d]; d = d + 1; }
        attn_forward(attn, h2, K24, V24, 24);
        when _best_match(attn.out, Z, N, D) == p { a3 = a3 + 1; }

        p = p + 1;
    }
    emit "EXP2 seed="; emit seed;
    emit " qnmf2="; emit q2; emit " mlp2="; emit m2; emit " ssm2="; emit s2; emit " attn2="; emit a2;
    emit " qnmf3="; emit q3; emit " mlp3="; emit m3; emit " ssm3="; emit s3; emit " attn3="; emit a3; emit "\n";
    yield 0;
}

process run_exp3(int64 seed) -> int64 {
    // Long-context retrieval: N=64 sequence items, query at offsets [0, 16, 32, 48, 63]
    int64 D = 16;
    int64 N = 64;
    array<float64> K = _q4_alloc_f64_arr(N * D);
    array<float64> V = _q4_alloc_f64_arr(N * D);
    int64 rng = seed + 99;
    int64 t = 0;
    cycle t < N {
        int64 d = 0;
        cycle d < D {
            rng = ((rng * 1103515245) + 12345) & 2147483647; K[(t * D) + d] = (((rng - 1073741824) * 1.0) / 1073741824.0);
            rng = ((rng * 1103515245) + 12345) & 2147483647; V[(t * D) + d] = (((rng - 1073741824) * 1.0) / 1073741824.0);
            d = d + 1;
        }
        _norm_vec(K, t * D, D); _norm_vec(V, t * D, D);
        t = t + 1;
    }

    QnmfV4Fabric qf = qnmf_v4_new(D, 4);
    NativeMLP mlp = mlp_new(D, 32, D, seed);
    DiagSSM ssm = ssm_new(D, 32, 0.90, seed);
    Attn1Head attn = attn_new(D, seed);

    array<float64> kv = _q4_alloc_f64_arr(D);
    array<float64> vv = _q4_alloc_f64_arr(D);
    ssm_reset(ssm);
    t = 0;
    cycle t < N {
        int64 d = 0;
        cycle d < D { kv[d] = K[(t * D) + d]; vv[d] = V[(t * D) + d]; d = d + 1; }
        int64 sl = qnmf_v4_select_slot(qf);
        qnmf_v4_store(qf, sl, kv, vv);
        // Online single-pass training for MLP and SSM recurrence
        mlp_train_step(mlp, kv, vv, 0.05);
        // SSM receives bound key+value stream, then queried with key
        array<float64> xv = _q4_alloc_f64_arr(D);
        d = 0; cycle d < D { xv[d] = 0.5 * (kv[d] + vv[d]); d = d + 1; }
        ssm_step(ssm, xv);
        t = t + 1;
    }

    array<int64> offs = [0, 16, 32, 48, 63];
    int64 q_ok = 0; int64 m_ok = 0; int64 s_ok = 0; int64 a_ok = 0;
    int64 oi = 0;
    cycle oi < 5 {
        int64 idx = offs[oi];
        int64 d = 0;
        cycle d < D { kv[d] = K[(idx * D) + d]; d = d + 1; }
        when qnmf_v4_query_best(qf, kv, V, N, 0.05, 0.0) == idx { q_ok = q_ok + 1; }
        mlp_forward(mlp, kv);
        when _best_match(mlp.y_pred, V, N, D) == idx { m_ok = m_ok + 1; }
        // SSM: query by stepping from current long-context state
        ssm_step(ssm, kv);
        when _best_match(ssm.y, V, N, D) == idx { s_ok = s_ok + 1; }
        attn_forward(attn, kv, K, V, N);
        when _best_match(attn.out, V, N, D) == idx { a_ok = a_ok + 1; }
        oi = oi + 1;
    }
    emit "EXP3 seed="; emit seed; emit " qnmf="; emit q_ok; emit " mlp="; emit m_ok;
    emit " ssm="; emit s_ok; emit " attn="; emit a_ok; emit "\n";
    yield 0;
}

process main() -> int64 {
    array<int64> seeds = [101, 202, 303, 404, 505];
    int64 i = 0;
    cycle i < 5 {
        run_exp1(seeds[i]);
        run_exp2(seeds[i]);
        run_exp3(seeds[i]);
        i = i + 1;
    }
    yield 0;
}
"@

$resB123 = Invoke-Ydv -Name "partB_123" -Source $partB123Src
Write-Host $resB123.Output.Trim()

# ----------------------------------------------------------------
# PART B (Exp 4, 5, 6): Continual Learning, Noisy/OOD Abstention, Language Modeling
# ----------------------------------------------------------------
$partB456Src = @"
import qnmf_cognition;

process _exp_approx(float64 x) -> float64 {
    float64 xc = x;
    when xc > 20.0 { xc = 20.0; }
    when xc < (0.0 - 20.0) { xc = 0.0 - 20.0; }
    float64 y = 1.0 + (xc / 256.0);
    int64 i = 0;
    cycle i < 8 { y = y * y; i = i + 1; }
    yield y;
}

process _norm_vec(array<float64> v, int64 off, int64 d) -> int64 {
    float64 n2 = 0.0;
    int64 i = 0;
    cycle i < d { float64 x = v[off + i]; n2 = n2 + (x * x); i = i + 1; }
    when n2 <= 0.000000001 { yield 0; }
    float64 g = 0.5 * (1.0 + n2);
    int64 it = 0;
    cycle it < 12 { g = 0.5 * (g + (n2 / g)); it = it + 1; }
    i = 0;
    cycle i < d { v[off + i] = v[off + i] / g; i = i + 1; }
    yield 0;
}

process _best_match(array<float64> pred, array<float64> cand_flat, int64 n_cand, int64 d) -> int64 {
    array<float64> cbuf = _q4_alloc_f64_arr(d);
    int64 best_i = 0;
    float64 best_sim = 0.0 - 2.0;
    int64 i = 0;
    cycle i < n_cand {
        int64 k = 0;
        cycle k < d { cbuf[k] = cand_flat[(i * d) + k]; k = k + 1; }
        float64 sim = qnmf_v4_cosine(pred, cbuf, d);
        when sim > best_sim { best_sim = sim; best_i = i; }
        i = i + 1;
    }
    yield best_i;
}

process _best_sim_val(array<float64> pred, array<float64> cand_flat, int64 n_cand, int64 d) -> float64 {
    array<float64> cbuf = _q4_alloc_f64_arr(d);
    float64 best_sim = 0.0 - 2.0;
    int64 i = 0;
    cycle i < n_cand {
        int64 k = 0;
        cycle k < d { cbuf[k] = cand_flat[(i * d) + k]; k = k + 1; }
        float64 sim = qnmf_v4_cosine(pred, cbuf, d);
        when sim > best_sim { best_sim = sim; }
        i = i + 1;
    }
    yield best_sim;
}

record DiagSSM {
    dim     = int64;
    n_state = int64;
    A       = array<float64>;
    B       = array<float64>;
    C       = array<float64>;
    b_out   = array<float64>;
    h       = array<float64>;
    y       = array<float64>;
}

process ssm_new(int64 d, int64 ns, float64 a_init, int64 seed) -> DiagSSM {
    array<float64> A = _q4_alloc_f64_arr(ns);
    array<float64> B = _q4_alloc_f64_arr(d * ns);
    array<float64> C = _q4_alloc_f64_arr(ns * d);
    array<float64> bo = _q4_alloc_f64_arr(d);
    array<float64> h = _q4_alloc_f64_arr(ns);
    array<float64> y = _q4_alloc_f64_arr(d);
    int64 rng = seed;
    int64 i = 0;
    cycle i < ns { A[i] = a_init; i = i + 1; }
    i = 0;
    cycle i < (d * ns) {
        rng = ((rng * 1103515245) + 12345) & 2147483647;
        B[i] = (((rng - 1073741824) * 1.0) / 1073741824.0) * 0.25;
        rng = ((rng * 1103515245) + 12345) & 2147483647;
        C[i] = (((rng - 1073741824) * 1.0) / 1073741824.0) * 0.25;
        i = i + 1;
    }
    yield record_init DiagSSM { dim = d, n_state = ns, A = A, B = B, C = C, b_out = bo, h = h, y = y };
}

process ssm_reset(DiagSSM s) -> int64 {
    array<float64> h = s.h;
    int64 i = 0;
    cycle i < s.n_state { h[i] = 0.0; i = i + 1; }
    yield 0;
}

process ssm_step(DiagSSM s, array<float64> x) -> int64 {
    array<float64> A = s.A; array<float64> B = s.B; array<float64> C = s.C;
    array<float64> bo = s.b_out; array<float64> h = s.h; array<float64> y = s.y;
    int64 j = 0;
    cycle j < s.n_state {
        float64 acc = A[j] * h[j];
        int64 i = 0;
        cycle i < s.dim { acc = acc + (x[i] * B[(i * s.n_state) + j]); i = i + 1; }
        h[j] = acc;
        j = j + 1;
    }
    int64 k = 0;
    cycle k < s.dim {
        float64 out = bo[k];
        j = 0;
        cycle j < s.n_state { out = out + (h[j] * C[(j * s.dim) + k]); j = j + 1; }
        y[k] = out;
        k = k + 1;
    }
    yield 0;
}

process ssm_train_step_nostate(DiagSSM s, array<float64> x, array<float64> target, float64 lr) -> float64 {
    ssm_step(s, x);
    array<float64> B = s.B; array<float64> C = s.C;
    array<float64> bo = s.b_out; array<float64> h = s.h; array<float64> y = s.y;
    array<float64> dy = _q4_alloc_f64_arr(s.dim);
    array<float64> dh = _q4_alloc_f64_arr(s.n_state);
    float64 loss = 0.0;
    int64 k = 0;
    cycle k < s.dim {
        float64 err = y[k] - target[k];
        loss = loss + (0.5 * err * err);
        dy[k] = err;
        k = k + 1;
    }
    int64 j = 0;
    cycle j < s.n_state {
        float64 g = 0.0;
        k = 0;
        cycle k < s.dim {
            g = g + (dy[k] * C[(j * s.dim) + k]);
            C[(j * s.dim) + k] = C[(j * s.dim) + k] - (lr * dy[k] * h[j]);
            k = k + 1;
        }
        dh[j] = g;
        j = j + 1;
    }
    k = 0;
    cycle k < s.dim { bo[k] = bo[k] - (lr * dy[k]); k = k + 1; }
    j = 0;
    cycle j < s.n_state {
        int64 i = 0;
        cycle i < s.dim {
            B[(i * s.n_state) + j] = B[(i * s.n_state) + j] - (lr * dh[j] * x[i]);
            i = i + 1;
        }
        j = j + 1;
    }
    yield loss;
}

process ssm_train_step(DiagSSM s, array<float64> x, array<float64> target, float64 lr) -> float64 {
    ssm_reset(s);
    yield ssm_train_step_nostate(s, x, target, lr);
}

record Attn1Head {
    dim = int64;
    Wq  = array<float64>;
    Wk  = array<float64>;
    Wv  = array<float64>;
    Wo  = array<float64>;
    out = array<float64>;
}

process attn_new(int64 d, int64 seed) -> Attn1Head {
    array<float64> wq = _q4_alloc_f64_arr(d * d);
    array<float64> wk = _q4_alloc_f64_arr(d * d);
    array<float64> wv = _q4_alloc_f64_arr(d * d);
    array<float64> wo = _q4_alloc_f64_arr(d * d);
    array<float64> out = _q4_alloc_f64_arr(d);
    int64 rng = seed;
    int64 r = 0;
    cycle r < d {
        int64 c = 0;
        cycle c < d {
            float64 eye = 0.0;
            when r == c { eye = 1.0; }
            rng = ((rng * 1103515245) + 12345) & 2147483647;
            float64 j1 = (((rng - 1073741824) * 1.0) / 1073741824.0) * 0.02;
            wq[(r * d) + c] = eye + j1;
            wk[(r * d) + c] = eye - j1;
            wv[(r * d) + c] = eye;
            wo[(r * d) + c] = eye;
            c = c + 1;
        }
        r = r + 1;
    }
    yield record_init Attn1Head { dim = d, Wq = wq, Wk = wk, Wv = wv, Wo = wo, out = out };
}

process attn_forward_vmix(Attn1Head a, array<float64> qx, array<float64> K_ctx, array<float64> V_ctx, int64 n_ctx, array<float64> vmix) -> int64 {
    int64 d = a.dim;
    array<float64> q = _q4_alloc_f64_arr(d);
    array<float64> scores = _q4_alloc_f64_arr(n_ctx);
    array<float64> Wq = a.Wq; array<float64> Wk = a.Wk; array<float64> Wv = a.Wv; array<float64> Wo = a.Wo;
    int64 c = 0;
    cycle c < d {
        vmix[c] = 0.0;
        float64 s = 0.0;
        int64 r = 0;
        cycle r < d { s = s + (qx[r] * Wq[(r * d) + c]); r = r + 1; }
        q[c] = s;
        c = c + 1;
    }
    float64 max_sc = 0.0 - 1000000.0;
    int64 t = 0;
    cycle t < n_ctx {
        float64 dot = 0.0;
        c = 0;
        cycle c < d {
            float64 kc = 0.0;
            int64 r = 0;
            cycle r < d { kc = kc + (K_ctx[(t * d) + r] * Wk[(r * d) + c]); r = r + 1; }
            dot = dot + (q[c] * kc);
            c = c + 1;
        }
        float64 sc = dot * 16.0;
        scores[t] = sc;
        when sc > max_sc { max_sc = sc; }
        t = t + 1;
    }
    float64 sum_e = 0.0;
    t = 0;
    cycle t < n_ctx {
        float64 e = _exp_approx(scores[t] - max_sc);
        scores[t] = e;
        sum_e = sum_e + e;
        t = t + 1;
    }
    t = 0;
    cycle t < n_ctx {
        float64 w = scores[t] / sum_e;
        c = 0;
        cycle c < d {
            float64 vc = 0.0;
            int64 r = 0;
            cycle r < d { vc = vc + (V_ctx[(t * d) + r] * Wv[(r * d) + c]); r = r + 1; }
            vmix[c] = vmix[c] + (w * vc);
            c = c + 1;
        }
        t = t + 1;
    }
    array<float64> out = a.out;
    c = 0;
    cycle c < d {
        float64 o = 0.0;
        int64 r = 0;
        cycle r < d { o = o + (vmix[r] * Wo[(r * d) + c]); r = r + 1; }
        out[c] = o;
        c = c + 1;
    }
    yield 0;
}

process attn_forward(Attn1Head a, array<float64> qx, array<float64> K_ctx, array<float64> V_ctx, int64 n_ctx) -> int64 {
    array<float64> vmix = _q4_alloc_f64_arr(a.dim);
    yield attn_forward_vmix(a, qx, K_ctx, V_ctx, n_ctx, vmix);
}

process attn_train_wo_step(Attn1Head a, array<float64> qx, array<float64> K_ctx, array<float64> V_ctx, int64 n_ctx, array<float64> target, float64 lr) -> float64 {
    int64 d = a.dim;
    array<float64> vmix = _q4_alloc_f64_arr(d);
    attn_forward_vmix(a, qx, K_ctx, V_ctx, n_ctx, vmix);
    array<float64> out = a.out;
    array<float64> Wo = a.Wo;
    float64 loss = 0.0;
    int64 c = 0;
    cycle c < d {
        float64 err = out[c] - target[c];
        loss = loss + (0.5 * err * err);
        int64 r = 0;
        cycle r < d {
            Wo[(r * d) + c] = Wo[(r * d) + c] - (lr * err * vmix[r]);
            r = r + 1;
        }
        c = c + 1;
    }
    yield loss;
}

process run_exp4(int64 seed) -> int64 {
    // Continual Learning & Forgetting: Task A (8 pairs) -> Task B (8 pairs)
    int64 D = 16;
    int64 N = 8;
    array<float64> KA = _q4_alloc_f64_arr(N * D); array<float64> VA = _q4_alloc_f64_arr(N * D);
    array<float64> KB = _q4_alloc_f64_arr(N * D); array<float64> VB = _q4_alloc_f64_arr(N * D);
    int64 rng = seed + 313;
    int64 p = 0;
    cycle p < N {
        int64 d = 0;
        cycle d < D {
            rng = ((rng * 1103515245) + 12345) & 2147483647; KA[(p * D) + d] = (((rng - 1073741824) * 1.0) / 1073741824.0);
            rng = ((rng * 1103515245) + 12345) & 2147483647; VA[(p * D) + d] = (((rng - 1073741824) * 1.0) / 1073741824.0);
            rng = ((rng * 1103515245) + 12345) & 2147483647; KB[(p * D) + d] = (((rng - 1073741824) * 1.0) / 1073741824.0);
            rng = ((rng * 1103515245) + 12345) & 2147483647; VB[(p * D) + d] = (((rng - 1073741824) * 1.0) / 1073741824.0);
            d = d + 1;
        }
        _norm_vec(KA, p * D, D); _norm_vec(VA, p * D, D);
        _norm_vec(KB, p * D, D); _norm_vec(VB, p * D, D);
        p = p + 1;
    }

    QnmfV4Fabric qf = qnmf_v4_new(D, 4);
    NativeMLP mlp = mlp_new(D, 32, D, seed);
    DiagSSM ssm = ssm_new(D, 32, 0.0, seed);
    Attn1Head attn = attn_new(D, seed);
    array<float64> kv = _q4_alloc_f64_arr(D);
    array<float64> vv = _q4_alloc_f64_arr(D);

    // Phase 1: Learn Task A (QNMF uses slots 0..1)
    p = 0;
    cycle p < N {
        int64 d = 0; cycle d < D { kv[d] = KA[(p * D) + d]; vv[d] = VA[(p * D) + d]; d = d + 1; }
        qnmf_v4_store(qf, p % 2, kv, vv);
        p = p + 1;
    }
    int64 ep = 0;
    cycle ep < 80 {
        p = 0;
        cycle p < N {
            int64 d = 0; cycle d < D { kv[d] = KA[(p * D) + d]; vv[d] = VA[(p * D) + d]; d = d + 1; }
            mlp_train_step(mlp, kv, vv, 0.08);
            ssm_train_step(ssm, kv, vv, 0.08);
            attn_train_wo_step(attn, kv, KA, VA, N, vv, 0.05);
            p = p + 1;
        }
        ep = ep + 1;
    }

    // Phase 2: Learn Task B (QNMF consolidates into slots 2..3; others overwrite without replay)
    p = 0;
    cycle p < N {
        int64 d = 0; cycle d < D { kv[d] = KB[(p * D) + d]; vv[d] = VB[(p * D) + d]; d = d + 1; }
        qnmf_v4_store(qf, 2 + (p % 2), kv, vv);
        p = p + 1;
    }
    ep = 0;
    cycle ep < 80 {
        p = 0;
        cycle p < N {
            int64 d = 0; cycle d < D { kv[d] = KB[(p * D) + d]; vv[d] = VB[(p * D) + d]; d = d + 1; }
            mlp_train_step(mlp, kv, vv, 0.08);
            ssm_train_step(ssm, kv, vv, 0.08);
            attn_train_wo_step(attn, kv, KB, VB, N, vv, 0.05);
            p = p + 1;
        }
        ep = ep + 1;
    }

    // Evaluate Task A retention (after Task B) & Task B accuracy
    int64 q_retA = 0; int64 m_retA = 0; int64 s_retA = 0; int64 a_retA = 0;
    int64 q_accB = 0; int64 m_accB = 0; int64 s_accB = 0; int64 a_accB = 0;
    p = 0;
    cycle p < N {
        int64 d = 0; cycle d < D { kv[d] = KA[(p * D) + d]; d = d + 1; }
        when qnmf_v4_query_best(qf, kv, VA, N, 0.1, 0.0) == p { q_retA = q_retA + 1; }
        mlp_forward(mlp, kv); when _best_match(mlp.y_pred, VA, N, D) == p { m_retA = m_retA + 1; }
        ssm_reset(ssm); ssm_step(ssm, kv); when _best_match(ssm.y, VA, N, D) == p { s_retA = s_retA + 1; }
        // Fixed 8-slot KV buffer now holds Task B (no replay of Task A)
        attn_forward(attn, kv, KB, VB, N); when _best_match(attn.out, VA, N, D) == p { a_retA = a_retA + 1; }

        d = 0; cycle d < D { kv[d] = KB[(p * D) + d]; d = d + 1; }
        when qnmf_v4_query_best(qf, kv, VB, N, 0.1, 0.0) == p { q_accB = q_accB + 1; }
        mlp_forward(mlp, kv); when _best_match(mlp.y_pred, VB, N, D) == p { m_accB = m_accB + 1; }
        ssm_reset(ssm); ssm_step(ssm, kv); when _best_match(ssm.y, VB, N, D) == p { s_accB = s_accB + 1; }
        attn_forward(attn, kv, KB, VB, N); when _best_match(attn.out, VB, N, D) == p { a_accB = a_accB + 1; }
        p = p + 1;
    }
    emit "EXP4 seed="; emit seed;
    emit " qnmfA="; emit q_retA; emit " mlpA="; emit m_retA; emit " ssmA="; emit s_retA; emit " attnA="; emit a_retA;
    emit " qnmfB="; emit q_accB; emit " mlpB="; emit m_accB; emit " ssmB="; emit s_accB; emit " attnB="; emit a_accB; emit "\n";
    yield 0;
}

process run_exp5(int64 seed) -> int64 {
    // Noisy/ambiguous input & OOD generalization + abstention
    int64 D = 16;
    int64 N = 8;
    array<float64> K = _q4_alloc_f64_arr(N * D);
    array<float64> V = _q4_alloc_f64_arr(N * D);
    int64 rng = seed + 515;
    int64 p = 0;
    cycle p < N {
        int64 d = 0;
        cycle d < D {
            rng = ((rng * 1103515245) + 12345) & 2147483647; K[(p * D) + d] = (((rng - 1073741824) * 1.0) / 1073741824.0);
            rng = ((rng * 1103515245) + 12345) & 2147483647; V[(p * D) + d] = (((rng - 1073741824) * 1.0) / 1073741824.0);
            d = d + 1;
        }
        _norm_vec(K, p * D, D); _norm_vec(V, p * D, D);
        p = p + 1;
    }

    QnmfV4Fabric qf = qnmf_v4_new(D, 4);
    NativeMLP mlp = mlp_new(D, 32, D, seed);
    NativeMLP mlp_gate = mlp_new(D, 16, 1, seed);
    DiagSSM ssm = ssm_new(D, 32, 0.0, seed);
    Attn1Head attn = attn_new(D, seed);
    array<float64> kv = _q4_alloc_f64_arr(D);
    array<float64> vv = _q4_alloc_f64_arr(D);
    array<float64> y1 = [1.0];

    p = 0;
    cycle p < N {
        int64 d = 0; cycle d < D { kv[d] = K[(p * D) + d]; vv[d] = V[(p * D) + d]; d = d + 1; }
        qnmf_v4_store(qf, p % 4, kv, vv);
        p = p + 1;
    }
    int64 ep = 0;
    cycle ep < 80 {
        p = 0;
        cycle p < N {
            int64 d = 0; cycle d < D { kv[d] = K[(p * D) + d]; vv[d] = V[(p * D) + d]; d = d + 1; }
            mlp_train_step(mlp, kv, vv, 0.08);
            mlp_train_step(mlp_gate, kv, y1, 0.08);
            ssm_train_step(ssm, kv, vv, 0.08);
            p = p + 1;
        }
        ep = ep + 1;
    }

    // 8 noisy ID queries + 8 OOD random queries
    int64 q_id = 0; int64 m_id = 0; int64 s_id = 0; int64 a_id = 0;
    int64 q_ood = 0; int64 m_ood = 0; int64 s_ood = 0; int64 a_ood = 0;
    int64 adapt_id = 0; int64 adapt_ood = 0;
    p = 0;
    cycle p < N {
        int64 d = 0;
        cycle d < D {
            rng = ((rng * 1103515245) + 12345) & 2147483647;
            kv[d] = K[(p * D) + d] + ((((rng - 1073741824) * 1.0) / 1073741824.0) * 0.12);
            d = d + 1;
        }
        when qnmf_v4_query_best(qf, kv, V, N, 0.45, 0.02) == p { q_id = q_id + 1; }
        when nn_adaptive_infer(mlp_gate, kv, 0.55) == 1 { adapt_id = adapt_id + 1; }
        mlp_forward(mlp, kv);
        when _best_sim_val(mlp.y_pred, V, N, D) >= 0.55 && _best_match(mlp.y_pred, V, N, D) == p { m_id = m_id + 1; }
        ssm_reset(ssm); ssm_step(ssm, kv);
        when _best_sim_val(ssm.y, V, N, D) >= 0.55 && _best_match(ssm.y, V, N, D) == p { s_id = s_id + 1; }
        attn_forward(attn, kv, K, V, N);
        when _best_sim_val(attn.out, V, N, D) >= 0.55 && _best_match(attn.out, V, N, D) == p { a_id = a_id + 1; }

        // OOD query
        d = 0;
        cycle d < D {
            rng = ((rng * 1103515245) + 12345) & 2147483647;
            kv[d] = (((rng - 1073741824) * 1.0) / 1073741824.0);
            d = d + 1;
        }
        _norm_vec(kv, 0, D);
        when qnmf_v4_query_best(qf, kv, V, N, 0.45, 0.02) == (0 - 1) { q_ood = q_ood + 1; }
        when nn_adaptive_infer(mlp_gate, kv, 0.55) == (0 - 1) { adapt_ood = adapt_ood + 1; }
        mlp_forward(mlp, kv);
        when _best_sim_val(mlp.y_pred, V, N, D) < 0.55 { m_ood = m_ood + 1; }
        ssm_reset(ssm); ssm_step(ssm, kv);
        when _best_sim_val(ssm.y, V, N, D) < 0.55 { s_ood = s_ood + 1; }
        attn_forward(attn, kv, K, V, N);
        when _best_sim_val(attn.out, V, N, D) < 0.55 { a_ood = a_ood + 1; }
        p = p + 1;
    }
    emit "EXP5 seed="; emit seed;
    emit " qid="; emit q_id; emit " mid="; emit m_id; emit " sid="; emit s_id; emit " aid="; emit a_id; emit " adid="; emit adapt_id;
    emit " qood="; emit q_ood; emit " mood="; emit m_ood; emit " sood="; emit s_ood; emit " aood="; emit a_ood; emit " adood="; emit adapt_ood; emit "\n";
    yield 0;
}

process run_exp6(int64 seed) -> int64 {
    // Synthetic Language Modeling next-token prediction: V=16, D=16, 6 train seqs (L=16), 4 test seqs (L=16)
    int64 V = 16;
    int64 D = 16;
    int64 L = 16;
    array<float64> E = _q4_alloc_f64_arr(V * D);
    int64 rng = seed + 777;
    int64 v = 0;
    cycle v < V {
        int64 d = 0;
        cycle d < D {
            rng = ((rng * 1103515245) + 12345) & 2147483647;
            E[(v * D) + d] = (((rng - 1073741824) * 1.0) / 1073741824.0);
            d = d + 1;
        }
        _norm_vec(E, v * D, D);
        v = v + 1;
    }

    int64 n_tr = 6;
    int64 n_te = 4;
    array<int64> tr_seq = _q4_alloc_i64_arr(n_tr * L);
    array<int64> te_seq = _q4_alloc_i64_arr(n_te * L);
    int64 s = 0;
    cycle s < n_tr {
        int64 t0 = (s * 2 + (seed % 5)) % V;
        int64 t1 = (s * 3 + 1) % V;
        tr_seq[s * L] = t0; tr_seq[(s * L) + 1] = t1;
        int64 t = 2;
        cycle t < L {
            int64 prev1 = tr_seq[(s * L) + t - 1];
            int64 prev2 = tr_seq[(s * L) + t - 2];
            int64 nxt = ((prev1 * 3) + prev2 + 1) % V;
            when (t % 4) == 0 { nxt = (prev1 + 5) % V; }
            tr_seq[(s * L) + t] = nxt;
            t = t + 1;
        }
        s = s + 1;
    }
    s = 0;
    cycle s < n_te {
        int64 t0 = (s * 2 + 1 + (seed % 7)) % V;
        int64 t1 = (s * 5 + 2) % V;
        te_seq[s * L] = t0; te_seq[(s * L) + 1] = t1;
        int64 t = 2;
        cycle t < L {
            int64 prev1 = te_seq[(s * L) + t - 1];
            int64 prev2 = te_seq[(s * L) + t - 2];
            int64 nxt = ((prev1 * 3) + prev2 + 1) % V;
            when (t % 4) == 0 { nxt = (prev1 + 5) % V; }
            te_seq[(s * L) + t] = nxt;
            t = t + 1;
        }
        s = s + 1;
    }

    QnmfV4Fabric qf = qnmf_v4_new(D, 4);
    NativeMLP mlp = mlp_new(D, 32, D, seed);
    DiagSSM ssm = ssm_new(D, 32, 0.65, seed);
    Attn1Head attn = attn_new(D, seed);

    array<float64> ctx = _q4_alloc_f64_arr(D);
    array<float64> tgt = _q4_alloc_f64_arr(D);
    array<float64> K_seq = _q4_alloc_f64_arr(L * D);
    array<float64> V_seq = _q4_alloc_f64_arr(L * D);

    // Store train transitions into QNMF
    s = 0;
    cycle s < n_tr {
        int64 t = 1;
        cycle t < (L - 1) {
            int64 c0 = tr_seq[(s * L) + t - 1];
            int64 c1 = tr_seq[(s * L) + t];
            int64 ytok = tr_seq[(s * L) + t + 1];
            int64 d = 0;
            cycle d < D {
                ctx[d] = (0.7 * E[(c1 * D) + d]) + (0.3 * E[(c0 * D) + d]);
                tgt[d] = E[(ytok * D) + d];
                d = d + 1;
            }
            int64 sl = qnmf_v4_select_slot(qf);
            qnmf_v4_store(qf, sl, ctx, tgt);
            t = t + 1;
        }
        s = s + 1;
    }

    // Train MLP, SSM, and Attention (Wo) over 30 epochs on train sequences
    int64 ep = 0;
    cycle ep < 30 {
        s = 0;
        cycle s < n_tr {
            ssm_reset(ssm);
            int64 t = 0;
            cycle t < (L - 1) {
                int64 tok = tr_seq[(s * L) + t];
                int64 ytok = tr_seq[(s * L) + t + 1];
                int64 prev = tok;
                when t > 0 { prev = tr_seq[(s * L) + t - 1]; }
                int64 d = 0;
                cycle d < D {
                    ctx[d] = (0.7 * E[(tok * D) + d]) + (0.3 * E[(prev * D) + d]);
                    tgt[d] = E[(ytok * D) + d];
                    K_seq[(t * D) + d] = ctx[d];
                    V_seq[(t * D) + d] = tgt[d];
                    d = d + 1;
                }
                mlp_train_step(mlp, ctx, tgt, 0.04);
                array<float64> xin = _q4_alloc_f64_arr(D);
                d = 0; cycle d < D { xin[d] = E[(tok * D) + d]; d = d + 1; }
                ssm_train_step_nostate(ssm, xin, tgt, 0.04);
                when t > 0 {
                    attn_train_wo_step(attn, ctx, K_seq, V_seq, t, tgt, 0.04);
                }
                t = t + 1;
            }
            s = s + 1;
        }
        ep = ep + 1;
    }

    // Evaluate held-out test sequences (4 * 14 = 56 predictions)
    int64 q_ok = 0; int64 m_ok = 0; int64 s_ok = 0; int64 a_ok = 0;
    int64 tot_eval = 0;
    s = 0;
    cycle s < n_te {
        ssm_reset(ssm);
        int64 t = 0;
        cycle t < (L - 1) {
            int64 tok = te_seq[(s * L) + t];
            int64 ytok = te_seq[(s * L) + t + 1];
            int64 prev = tok;
            when t > 0 { prev = te_seq[(s * L) + t - 1]; }
            int64 d = 0;
            cycle d < D {
                ctx[d] = (0.7 * E[(tok * D) + d]) + (0.3 * E[(prev * D) + d]);
                K_seq[(t * D) + d] = ctx[d];
                V_seq[(t * D) + d] = E[(ytok * D) + d];
                d = d + 1;
            }
            when qnmf_v4_query_best(qf, ctx, E, V, 0.05, 0.0) == ytok { q_ok = q_ok + 1; }
            mlp_forward(mlp, ctx);
            when _best_match(mlp.y_pred, E, V, D) == ytok { m_ok = m_ok + 1; }
            array<float64> xin = _q4_alloc_f64_arr(D);
            d = 0; cycle d < D { xin[d] = E[(tok * D) + d]; d = d + 1; }
            ssm_step(ssm, xin);
            when _best_match(ssm.y, E, V, D) == ytok { s_ok = s_ok + 1; }
            when t > 0 {
                attn_forward(attn, ctx, K_seq, V_seq, t);
                when _best_match(attn.out, E, V, D) == ytok { a_ok = a_ok + 1; }
            }
            tot_eval = tot_eval + 1;
            t = t + 1;
        }
        s = s + 1;
    }
    emit "EXP6 seed="; emit seed; emit " tot="; emit tot_eval;
    emit " qnmf="; emit q_ok; emit " mlp="; emit m_ok; emit " ssm="; emit s_ok; emit " attn="; emit a_ok; emit "\n";
    yield 0;
}

process main() -> int64 {
    array<int64> seeds = [101, 202, 303, 404, 505];
    int64 i = 0;
    cycle i < 5 {
        run_exp4(seeds[i]);
        run_exp5(seeds[i]);
        run_exp6(seeds[i]);
        i = i + 1;
    }
    yield 0;
}
"@

$resB456 = Invoke-Ydv -Name "partB_456" -Source $partB456Src
Write-Host $resB456.Output.Trim()

# ----------------------------------------------------------------
# PART B (Exp 7): Memory, Q8 Compression & CPU Latency/Throughput
# ----------------------------------------------------------------
$partB7Src = @"
import inference_engine;
import qnmf_lowcost;
import ai_ir;

process _abs_f(float64 x) -> float64 {
    when x < 0.0 { yield 0.0 - x; }
    yield x;
}

process run_exp7() -> int64 {
    // 7A: QnmfV4Fabric (D=32, S=8) -> QnmfCompactQ8
    int64 D = 32;
    int64 S = 8;
    int64 N = 16;
    QnmfV4Fabric qf = qnmf_v4_new(D, S);
    array<float64> keys = _q4_alloc_f64_arr(N * D);
    array<float64> vals = _q4_alloc_f64_arr(N * D);
    array<float64> kv = _q4_alloc_f64_arr(D);
    array<float64> vv = _q4_alloc_f64_arr(D);
    array<float64> out_f = _q4_alloc_f64_arr(D);
    array<float64> out_q = _q4_alloc_f64_arr(D);

    int64 rng = 101;
    int64 p = 0;
    cycle p < N {
        int64 d = 0;
        cycle d < D {
            rng = ((rng * 1103515245) + 12345) & 2147483647; keys[(p * D) + d] = (((rng - 1073741824) * 1.0) / 1073741824.0);
            rng = ((rng * 1103515245) + 12345) & 2147483647; vals[(p * D) + d] = (((rng - 1073741824) * 1.0) / 1073741824.0);
            d = d + 1;
        }
        d = 0; cycle d < D { kv[d] = keys[(p * D) + d]; vv[d] = vals[(p * D) + d]; d = d + 1; }
        qnmf_v4_store(qf, p % S, kv, vv);
        p = p + 1;
    }

    QnmfCompactQ8 q8 = qnmf_q8_from_v4(qf);
    int64 qnmf_f64_B = S * D * D * 8;
    int64 qnmf_q8_B = q8.bytes_used;

    float64 max_qnmf_err = 0.0;
    p = 0;
    cycle p < N {
        int64 d = 0; cycle d < D { kv[d] = keys[(p * D) + d]; d = d + 1; }
        qnmf_v4_recall_slot(qf, p % S, kv, out_f);
        qnmf_q8_recall_slot(q8, p % S, kv, out_q);
        d = 0;
        cycle d < D {
            float64 diff = _abs_f(out_f[d] - out_q[d]);
            when diff > max_qnmf_err { max_qnmf_err = diff; }
            d = d + 1;
        }
        p = p + 1;
    }

    int64 t0 = GetTickCount64();
    int64 it = 0;
    cycle it < 2000 {
        qnmf_v4_recall_slot(qf, it % S, kv, out_f);
        it = it + 1;
    }
    int64 t1 = GetTickCount64();
    int64 qnmf_f64_ms = t1 - t0;

    t0 = GetTickCount64();
    it = 0;
    cycle it < 2000 {
        qnmf_q8_recall_slot(q8, it % S, kv, out_q);
        it = it + 1;
    }
    t1 = GetTickCount64();
    int64 qnmf_q8_ms = t1 - t0;

    // 7B: NativeMLP(16, 32, 1) -> ie_from_mlp_q8
    NativeMLP mlp = mlp_new(16, 32, 1, 101);
    LowCostQ8MLP qmlp = ie_from_mlp_q8(mlp);
    int64 mlp_f64_B = ((16 * 32) + 32 + 32 + 1) * 8;
    int64 mlp_q8_B = (16 * 32) + 32 + ((32 + 1) * 8);
    array<float64> xm = _q4_alloc_f64_arr(16);
    int64 i = 0; cycle i < 16 { xm[i] = 0.25; i = i + 1; }
    mlp_forward(mlp, xm);
    float64 mf_pred = mlp.y_pred[0];
    float64 mq_pred = ie_q8_infer(qmlp, xm);
    float64 mlp_q8_err = _abs_f(mf_pred - mq_pred);

    t0 = GetTickCount64();
    it = 0;
    cycle it < 5000 { mlp_forward(mlp, xm); it = it + 1; }
    t1 = GetTickCount64();
    int64 mlp_f64_ms = t1 - t0;

    t0 = GetTickCount64();
    it = 0;
    cycle it < 5000 { ie_q8_infer(qmlp, xm); it = it + 1; }
    t1 = GetTickCount64();
    int64 mlp_q8_ms = t1 - t0;

    // 7C: ai_q8_matmul_into & ai_fused_linear_relu_into vs unfused (16x16)
    int64 M = 16;
    array<float64> da = _q4_alloc_f64_arr(M * M);
    array<float64> db = _q4_alloc_f64_arr(M * M);
    array<float64> dbi = _q4_alloc_f64_arr(M);
    array<float64> do1 = _q4_alloc_f64_arr(M * M);
    array<float64> do2 = _q4_alloc_f64_arr(M * M);
    array<float64> doq = _q4_alloc_f64_arr(M * M);
    array<float64> dt1 = _q4_alloc_f64_arr(M * M);
    array<float64> dt2 = _q4_alloc_f64_arr(M * M);
    i = 0;
    cycle i < (M * M) {
        rng = ((rng * 1103515245) + 12345) & 2147483647;
        da[i] = (((rng - 1073741824) * 1.0) / 1073741824.0);
        rng = ((rng * 1103515245) + 12345) & 2147483647;
        db[i] = (((rng - 1073741824) * 1.0) / 1073741824.0);
        i = i + 1;
    }
    i = 0; cycle i < M { dbi[i] = 0.1; i = i + 1; }
    Tensor2D ta = tensor2d_from_arr(M, M, da);
    Tensor2D tb = tensor2d_from_arr(M, M, db);
    Tensor2D tbi = tensor2d_from_arr(1, M, dbi);
    Tensor2D to1 = tensor2d_from_arr(M, M, do1);
    Tensor2D to2 = tensor2d_from_arr(M, M, do2);
    Tensor2D toq = tensor2d_from_arr(M, M, doq);
    Tensor2D tt1 = tensor2d_from_arr(M, M, dt1);
    Tensor2D tt2 = tensor2d_from_arr(M, M, dt2);

    ai_fused_linear_relu_into(ta, tb, tbi, to1);
    ai_unfused_linear_relu_into(ta, tb, tbi, tt1, tt2, to2);
    float64 fuse_diff = 0.0;
    i = 0;
    cycle i < (M * M) {
        float64 df = _abs_f(do1[i] - do2[i]);
        when df > fuse_diff { fuse_diff = df; }
        i = i + 1;
    }

    QuantTensorQ8 qa = ai_quantize_q8(ta);
    QuantTensorQ8 qb = ai_quantize_q8(tb);
    ai_q8_matmul_into(qa, qb, toq);
    tensor2d_matmul_into(ta, tb, tt1);
    float64 q8_mm_err = 0.0;
    i = 0;
    cycle i < (M * M) {
        float64 df = _abs_f(doq[i] - dt1[i]);
        when df > q8_mm_err { q8_mm_err = df; }
        i = i + 1;
    }

    t0 = GetTickCount64();
    it = 0; cycle it < 1000 { ai_fused_linear_relu_into(ta, tb, tbi, to1); it = it + 1; }
    t1 = GetTickCount64();
    int64 fused_ms = t1 - t0;

    t0 = GetTickCount64();
    it = 0; cycle it < 1000 { ai_unfused_linear_relu_into(ta, tb, tbi, tt1, tt2, to2); it = it + 1; }
    t1 = GetTickCount64();
    int64 unfused_ms = t1 - t0;

    t0 = GetTickCount64();
    it = 0; cycle it < 1000 { ai_q8_matmul_into(qa, qb, toq); it = it + 1; }
    t1 = GetTickCount64();
    int64 q8_mm_ms = t1 - t0;

    int64 qerr_e6 = max_qnmf_err * 1000000.0;
    int64 merr_e6 = mlp_q8_err * 1000000.0;
    int64 fdiff_e9 = fuse_diff * 1000000000.0;
    int64 mmerr_e6 = q8_mm_err * 1000000.0;

    emit "EXP7_QNMF f64_B="; emit qnmf_f64_B; emit " q8_B="; emit qnmf_q8_B;
    emit " err_e6="; emit qerr_e6; emit " f64_ms="; emit qnmf_f64_ms; emit " q8_ms="; emit qnmf_q8_ms; emit "\n";
    emit "EXP7_MLP f64_B="; emit mlp_f64_B; emit " q8_B="; emit mlp_q8_B;
    emit " err_e6="; emit merr_e6; emit " f64_ms="; emit mlp_f64_ms; emit " q8_ms="; emit mlp_q8_ms; emit "\n";
    emit "EXP7_AI fuse_diff_e9="; emit fdiff_e9; emit " fused_ms="; emit fused_ms; emit " unfused_ms="; emit unfused_ms;
    emit " q8_mm_err_e6="; emit mmerr_e6; emit " q8_mm_ms="; emit q8_mm_ms; emit "\n";
    yield 0;
}

process main() -> int64 {
    run_exp7();
    yield 0;
}
"@

$resB7 = Invoke-Ydv -Name "partB_7" -Source $partB7Src
Write-Host $resB7.Output.Trim()

# ----------------------------------------------------------------
# STATISTICAL AGGREGATION (Mean, Std, 95% CI, Cohen's d, Honest Verdict)
# ----------------------------------------------------------------
$flatOut = (($resB123.Output + "`n" + $resB456.Output) -replace "\r?\n\s+", " ")
$allLines = ($flatOut -split "(?=EXP\d\b)") | ForEach-Object { $_.Trim() } | Where-Object { $_ -ne '' }
function Parse-Metric([string]$Prefix, [string]$Key, [double]$Denom = 1.0) {
    $vals = @()
    foreach ($ln in $allLines) {
        if ($ln -match "^$Prefix\b" -and $ln -match "\b$Key=(\d+)") {
            $vals += ([double]$Matches[1] / $Denom)
        }
    }
    return $vals
}

Write-Host "`n================================================================"
Write-Host "PART B STATISTICAL SUMMARY (5 SEEDS: 101, 202, 303, 404, 505)"
Write-Host "================================================================"

$experiments = @(
    @{ Name = "Exp1 Associative Recall (N=16, noisy)"; Prefix = "EXP1"; Denom = 16.0; Q = "qnmf"; M = "mlp"; S = "ssm"; A = "attn" },
    @{ Name = "Exp2a Compositional 2-Hop (N=8)";       Prefix = "EXP2"; Denom = 8.0;  Q = "qnmf2"; M = "mlp2"; S = "ssm2"; A = "attn2" },
    @{ Name = "Exp2b Compositional 3-Hop (N=8)";       Prefix = "EXP2"; Denom = 8.0;  Q = "qnmf3"; M = "mlp3"; S = "ssm3"; A = "attn3" },
    @{ Name = "Exp3 Long-Context Retrieval (N=64)";    Prefix = "EXP3"; Denom = 5.0;  Q = "qnmf"; M = "mlp"; S = "ssm"; A = "attn" },
    @{ Name = "Exp4 Continual Task-A Retention (N=8)"; Prefix = "EXP4"; Denom = 8.0;  Q = "qnmfA"; M = "mlpA"; S = "ssmA"; A = "attnA" },
    @{ Name = "Exp5a Noisy ID Accuracy (N=8)";         Prefix = "EXP5"; Denom = 8.0;  Q = "qid"; M = "mid"; S = "sid"; A = "aid" },
    @{ Name = "Exp5b OOD Abstention Rate (N=8)";       Prefix = "EXP5"; Denom = 8.0;  Q = "qood"; M = "mood"; S = "sood"; A = "aood" },
    @{ Name = "Exp6 LM Held-Out Next-Token (N=60)";    Prefix = "EXP6"; Denom = 60.0; Q = "qnmf"; M = "mlp"; S = "ssm"; A = "attn" }
)

$wins = @{ QNMF = 0; MLP = 0; SSM = 0; ATTN = 0 }
foreach ($e in $experiments) {
    $qv = Parse-Metric $e.Prefix $e.Q $e.Denom
    $mv = Parse-Metric $e.Prefix $e.M $e.Denom
    $sv = Parse-Metric $e.Prefix $e.S $e.Denom
    $av = Parse-Metric $e.Prefix $e.A $e.Denom

    $qs = Get-Stats $qv; $ms = Get-Stats $mv; $ss = Get-Stats $sv; $as = Get-Stats $av
    $d_qm = Get-CohensD $qv $mv
    $d_qs = Get-CohensD $qv $sv
    $d_qa = Get-CohensD $qv $av

    $bestMean = [Math]::Max([Math]::Max($qs.Mean, $ms.Mean), [Math]::Max($ss.Mean, $as.Mean))
    if ([Math]::Abs($qs.Mean - $bestMean) -lt 1e-6) { $wins.QNMF++ }
    if ([Math]::Abs($ms.Mean - $bestMean) -lt 1e-6) { $wins.MLP++ }
    if ([Math]::Abs($ss.Mean - $bestMean) -lt 1e-6) { $wins.SSM++ }
    if ([Math]::Abs($as.Mean - $bestMean) -lt 1e-6) { $wins.ATTN++ }

    Write-Host ("{0,-38} | QNMF={1:P1}+/-{2:P1} | MLP={3:P1}+/-{4:P1} | SSM={5:P1}+/-{6:P1} | ATTN={7:P1}+/-{8:P1} | d(Q-M)={9:F2} d(Q-S)={10:F2} d(Q-A)={11:F2}" -f `
        $e.Name, $qs.Mean, $qs.CI95, $ms.Mean, $ms.CI95, $ss.Mean, $ss.CI95, $as.Mean, $as.CI95, $d_qm, $d_qs, $d_qa)
}

$verdict = "MIXED"
if ($wins.QNMF -gt $wins.ATTN -and $wins.QNMF -gt $wins.MLP -and $wins.QNMF -gt $wins.SSM) { $verdict = "QNMF WINS" }
elseif ($wins.ATTN -gt $wins.QNMF -and $wins.ATTN -gt $wins.MLP -and $wins.ATTN -gt $wins.SSM) { $verdict = "TRANSFORMER WINS" }
elseif ($wins.SSM -gt $wins.QNMF -and $wins.SSM -gt $wins.MLP -and $wins.SSM -gt $wins.ATTN) { $verdict = "SSM WINS" }

Write-Host "`nTask-Level Top-Mean Counts: QNMF=$($wins.QNMF) MLP=$($wins.MLP) SSM=$($wins.SSM) ATTN=$($wins.ATTN)"
Write-Host "HONEST SCIENTIFIC VERDICT: $verdict"

Remove-Item $TmpDir -Recurse -Force -ErrorAction SilentlyContinue
exit 0
