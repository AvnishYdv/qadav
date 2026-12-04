$ErrorActionPreference = "Stop"
$Root = (Resolve-Path "$PSScriptRoot\..").Path
Set-Location $Root
$Compiler = Join-Path $Root "bin\qyn_native.exe"
$StdlibDir = Join-Path $Root "stdlib"
$TmpDir = Join-Path $Root "TMP\phase0h_bench"
if (Test-Path $TmpDir) { Remove-Item $TmpDir -Recurse -Force }
New-Item -ItemType Directory -Force -Path $TmpDir | Out-Null

function Invoke-Ydv {
    param([string]$Name, [string]$Source)
    $ydvPath = Join-Path $TmpDir "$Name.ydv"
    $exePath = Join-Path $TmpDir "$Name.exe"
    [System.IO.File]::WriteAllText($ydvPath, $Source, [System.Text.Encoding]::UTF8)
    $buildOut = & $Compiler $ydvPath -I $StdlibDir --ir-backend -o $exePath 2>&1
    if ($LASTEXITCODE -ne 0) { throw "Compile failed for $Name (rc=$LASTEXITCODE): $buildOut" }
    $sw = [System.Diagnostics.Stopwatch]::StartNew()
    $runOut = & $exePath 2>&1
    $rc = $LASTEXITCODE
    $sw.Stop()
    if ($rc -ne 0) { throw "Run failed for $Name (rc=$rc): $runOut" }
    return [PSCustomObject]@{
        Output = ($runOut | Out-String)
        ElapsedMs = $sw.ElapsedMilliseconds
        ExeBytes = (Get-Item $exePath).Length
    }
}

# ==============================================================================
# PART 1: Latency, Throughput, Memory & Context-Scaling (N = 16, 64, 128, 256)
# Measures: QNMF-Orig vs QNMF-0H (F64) vs QNMF-0H (Q8-Fast) vs NativeTransformer
# ==============================================================================
$scaleSrc = @'
import qnmf_v4;
import qnmf_cognition;
import qnmf_lowcost;
import ai_ir;
import tensor_ir;
import transformer_native;

declare i64 @GetTickCount64()

process _fill_vec(array<float64> v, int64 d, int64 seed) -> int64 {
    int64 r = seed;
    int64 i = 0;
    float64 n2 = 0.0;
    cycle i < d {
        r = ((r * 1103515245) + 12345) & 2147483647;
        float64 x = (((r - 1073741824) * 1.0) / 1073741824.0);
        v[i] = x;
        n2 = n2 + (x * x);
        i = i + 1;
    }
    float64 inv = 1.0 / nn_sqrt_f64(n2 + 0.000001);
    i = 0;
    cycle i < d { v[i] = v[i] * inv; i = i + 1; }
    yield r;
}

process run_scale_bench(int64 d, int64 n_ctx, int64 n_slots, int64 trials) -> int64 {
    // Setup QNMF-Orig and QNMF-0H
    QnmfV4Fabric vf_orig = qnmf_v4_new(d, n_slots);
    QnmfV4Fabric vf_0h = qnmf_v4_new(d, n_slots);
    array<float64> slot_keys = _q4_alloc_f64_arr(n_slots * d);
    array<float64> protos = _q4_alloc_f64_arr(n_ctx * d);
    array<float64> k = _q4_alloc_f64_arr(d);
    array<float64> v = _q4_alloc_f64_arr(d);
    array<float64> rec = _q4_alloc_f64_arr(d);
    int64 max_per_slot = (n_ctx + n_slots - 1) / n_slots;

    int64 rng = 101 + n_ctx;
    int64 i = 0;
    cycle i < n_ctx {
        rng = _fill_vec(k, d, rng);
        int64 j = 0;
        cycle j < d { protos[(i * d) + j] = k[j]; v[j] = k[j]; j = j + 1; }
        int64 s_orig = i % n_slots;
        qnmf_v4_store(vf_orig, s_orig, k, v);
        qnmf_v4_store_routed(vf_0h, k, v, slot_keys, max_per_slot);
        i = i + 1;
    }

    // Q8 setup
    QnmfCompactQ8 q8 = qnmf_q8_from_v4(vf_0h);
    array<int64> qw = qnmf_q8_make_word_view(q8);
    array<int64> qi = _q4_alloc_i64_arr(d);

    // Transformer setup (causal multi-head attention, d_model=d, 2 heads, d_ff=2*d, max_seq=n_ctx)
    NativeTransformer tf = tf_new(n_ctx, d, 2, d * 2, n_ctx, 101);
    array<int64> toks = _q4_alloc_i64_arr(n_ctx);
    array<int64> tgts = _q4_alloc_i64_arr(n_ctx);
    i = 0;
    cycle i < n_ctx { toks[i] = i % n_ctx; tgts[i] = (i + 1) % n_ctx; i = i + 1; }

    // 1. Measure QNMF-Orig recall + query_best across `trials` iterations
    int64 t0 = GetTickCount64();
    int64 tr = 0;
    int64 hits_orig = 0;
    cycle tr < trials {
        int64 idx = tr % n_ctx;
        int64 j = 0;
        cycle j < d { k[j] = protos[(idx * d) + j]; j = j + 1; }
        int64 got = qnmf_v4_query_best_buf(vf_orig, k, protos, n_ctx, 0.2, 0.0, rec);
        when got == idx { hits_orig = hits_orig + 1; }
        tr = tr + 1;
    }
    int64 t1 = GetTickCount64();
    int64 orig_ms = t1 - t0;

    // 2. Measure QNMF-0H routed recall across `trials` iterations
    t0 = GetTickCount64();
    tr = 0;
    int64 hits_0h = 0;
    cycle tr < trials {
        int64 idx = tr % n_ctx;
        int64 j = 0;
        cycle j < d { k[j] = protos[(idx * d) + j]; j = j + 1; }
        int64 got = qnmf_v4_query_routed_buf(vf_0h, k, slot_keys, protos, n_ctx, 0.2, 0.0, rec);
        when got == idx { hits_0h = hits_0h + 1; }
        tr = tr + 1;
    }
    t1 = GetTickCount64();
    int64 q0h_ms = t1 - t0;

    // 3. Measure QNMF-0H slot-matvec only (F64 vs Q8-Ref vs Q8-Fast) over 4000 calls
    t0 = GetTickCount64();
    tr = 0;
    cycle tr < 4000 {
        int64 s = tr % n_slots;
        qnmf_v4_recall_slot(vf_0h, s, k, rec);
        tr = tr + 1;
    }
    t1 = GetTickCount64();
    int64 mv_f64_ms = t1 - t0;

    t0 = GetTickCount64();
    tr = 0;
    cycle tr < 4000 {
        int64 s = tr % n_slots;
        qnmf_q8_recall_slot(q8, s, k, rec);
        tr = tr + 1;
    }
    t1 = GetTickCount64();
    int64 mv_q8ref_ms = t1 - t0;

    t0 = GetTickCount64();
    tr = 0;
    cycle tr < 4000 {
        int64 s = tr % n_slots;
        qnmf_q8_recall_slot_fast(q8, s, k, rec, qi, qw);
        tr = tr + 1;
    }
    t1 = GetTickCount64();
    int64 mv_q8fast_ms = t1 - t0;

    // 4. Measure QNMF-0H sequence-equivalent forward (n_ctx routed recalls) vs NativeTransformer forward (n_ctx tokens)
    int64 seq_iters = 20;
    when n_ctx >= 128 { seq_iters = 5; }
    t0 = GetTickCount64();
    tr = 0;
    cycle tr < seq_iters {
        int64 pos = 0;
        cycle pos < n_ctx {
            int64 j = 0;
            cycle j < d { k[j] = protos[(pos * d) + j]; j = j + 1; }
            int64 rs = qnmf_v4_route_slot_by_key(vf_0h, k, slot_keys);
            when rs >= 0 { qnmf_v4_recall_slot(vf_0h, rs, k, rec); }
            pos = pos + 1;
        }
        tr = tr + 1;
    }
    t1 = GetTickCount64();
    int64 qseq_ms = t1 - t0;

    t0 = GetTickCount64();
    tr = 0;
    cycle tr < seq_iters {
        int64 pos = 0;
        cycle pos < n_ctx {
            int64 j = 0;
            cycle j < d { k[j] = protos[(pos * d) + j]; j = j + 1; }
            int64 rs = qnmf_v4_route_slot_by_key(vf_0h, k, slot_keys);
            when rs >= 0 { qnmf_q8_recall_slot_fast(q8, rs, k, rec, qi, qw); }
            pos = pos + 1;
        }
        tr = tr + 1;
    }
    t1 = GetTickCount64();
    int64 qseq_q8_ms = t1 - t0;

    t0 = GetTickCount64();
    tr = 0;
    cycle tr < seq_iters {
        tf_forward_seq(tf, toks, n_ctx);
        tr = tr + 1;
    }
    t1 = GetTickCount64();
    int64 tfseq_ms = t1 - t0;

    // 5. Training step timing (5 steps)
    t0 = GetTickCount64();
    tr = 0;
    cycle tr < 5 {
        tf_train_seq_ce(tf, toks, tgts, n_ctx, 0.01);
        tr = tr + 1;
    }
    t1 = GetTickCount64();
    int64 tftrain_ms = t1 - t0;

    int64 q_mem_f64 = n_slots * d * d * 8;
    int64 q_mem_q8 = q8.bytes_used;
    int64 tf_params = tf_param_count(tf);
    int64 tf_mem_b = tf_params * 8;

    emit "SCALE d="; emit d; emit " n="; emit n_ctx; emit " slots="; emit n_slots; emit " seq_iters="; emit seq_iters;
    emit " orig_ms="; emit orig_ms; emit " q0h_ms="; emit q0h_ms;
    emit " hits_orig="; emit hits_orig; emit "/"; emit trials;
    emit " hits_0h="; emit hits_0h; emit "/"; emit trials;
    emit " mv_f64_ms="; emit mv_f64_ms; emit " mv_q8ref_ms="; emit mv_q8ref_ms; emit " mv_q8fast_ms="; emit mv_q8fast_ms;
    emit " qseq_ms="; emit qseq_ms; emit " qseq_q8_ms="; emit qseq_q8_ms; emit " tfseq_ms="; emit tfseq_ms;
    emit " tftrain_ms="; emit tftrain_ms;
    emit " q_mem_f64="; emit q_mem_f64; emit " q_mem_q8="; emit q_mem_q8; emit " tf_mem_b="; emit tf_mem_b; emit " tf_params="; emit tf_params;
    emit "\n";
    yield 0;
}

process main() -> int64 {
    run_scale_bench(16, 16, 4, 64);
    run_scale_bench(32, 64, 16, 64);
    run_scale_bench(32, 128, 32, 128);
    run_scale_bench(32, 256, 64, 256);
    yield 0;
}
'@

Write-Host "Running Part 1: Multi-Scale Latency, Memory, Retrieval & Context-Scaling..."
$r1 = Invoke-Ydv "scale_bench" $scaleSrc
Write-Host $r1.Output
Write-Host "Binary Size: $($r1.ExeBytes) bytes | Total Elapsed: $($r1.ElapsedMs) ms"

# ==============================================================================
# PART 2: 5-Seed Controlled Capability, Learning, Latency (Median/P95/P99) & Fused Kernel
# ==============================================================================
$part2Src = @'
import qnmf_v4;
import qnmf_cognition;
import qnmf_lowcost;
import ai_ir;
import tensor_ir;
import transformer_native;

declare i64 @GetTickCount64()

process _fill_vec(array<float64> v, int64 d, int64 seed) -> int64 {
    int64 r = seed;
    int64 i = 0;
    float64 n2 = 0.0;
    cycle i < d {
        r = ((r * 1103515245) + 12345) & 2147483647;
        float64 x = (((r - 1073741824) * 1.0) / 1073741824.0);
        v[i] = x;
        n2 = n2 + (x * x);
        i = i + 1;
    }
    float64 inv = 1.0 / nn_sqrt_f64(n2 + 0.000001);
    i = 0;
    cycle i < d { v[i] = v[i] * inv; i = i + 1; }
    yield r;
}

process _add_noise(array<float64> src, array<float64> dst, int64 d, int64 seed, float64 amp) -> int64 {
    int64 r = seed;
    int64 i = 0;
    cycle i < d {
        r = ((r * 1103515245) + 12345) & 2147483647;
        float64 nx = (((r - 1073741824) * 1.0) / 1073741824.0) * amp;
        dst[i] = src[i] + nx;
        i = i + 1;
    }
    yield r;
}

process run_seed(int64 seed) -> int64 {
    // A. N=64 Noisy Retrieval (D=32, 16 slots): QNMF-Orig vs QNMF-0H (F64)
    int64 d = 32; int64 n64 = 64; int64 slots = 16;
    QnmfV4Fabric vf_o = qnmf_v4_new(d, slots);
    QnmfV4Fabric vf_n = qnmf_v4_new(d, slots);
    array<float64> skeys = _q4_alloc_f64_arr(slots * d);
    array<float64> protos = _q4_alloc_f64_arr(n64 * d);
    array<float64> k = _q4_alloc_f64_arr(d);
    array<float64> v = _q4_alloc_f64_arr(d);
    array<float64> qn = _q4_alloc_f64_arr(d);
    array<float64> rec = _q4_alloc_f64_arr(d);
    int64 rng = seed;
    int64 i = 0;
    cycle i < n64 {
        rng = _fill_vec(k, d, rng);
        int64 j = 0;
        cycle j < d { protos[(i * d) + j] = k[j]; v[j] = k[j]; j = j + 1; }
        qnmf_v4_store(vf_o, i % slots, k, v);
        qnmf_v4_store_routed(vf_n, k, v, skeys, 4);
        i = i + 1;
    }
    int64 hit_o64 = 0; int64 hit_n64 = 0;
    i = 0;
    cycle i < n64 {
        int64 j = 0;
        cycle j < d { k[j] = protos[(i * d) + j]; j = j + 1; }
        rng = _add_noise(k, qn, d, rng, 0.08);
        when qnmf_v4_query_best_buf(vf_o, qn, protos, n64, 0.2, 0.0, rec) == i { hit_o64 = hit_o64 + 1; }
        when qnmf_v4_query_routed_buf(vf_n, qn, skeys, protos, n64, 0.2, 0.0, rec) == i { hit_n64 = hit_n64 + 1; }
        i = i + 1;
    }

    // B. 2-Hop & 3-Hop Compositional Recall (N=8, D=16, 8 slots): QNMF-Orig vs QNMF-0H Clean-Snap
    int64 d2 = 16; int64 n2 = 8;
    QnmfV4Fabric mh_o = qnmf_v4_new(d2, 4);
    QnmfV4Fabric mh_n = qnmf_v4_new(d2, 8);
    array<float64> sk2 = _q4_alloc_f64_arr(8 * d2);
    array<float64> p2 = _q4_alloc_f64_arr(n2 * d2);
    array<float64> k2 = _q4_alloc_f64_arr(d2);
    array<float64> v2 = _q4_alloc_f64_arr(d2);
    array<float64> rec2 = _q4_alloc_f64_arr(d2);
    array<float64> cur2 = _q4_alloc_f64_arr(d2);
    i = 0;
    cycle i < n2 {
        rng = _fill_vec(k2, d2, rng);
        int64 j = 0;
        cycle j < d2 { p2[(i * d2) + j] = k2[j]; j = j + 1; }
        i = i + 1;
    }
    // Chain i -> (i+1)%8
    i = 0;
    cycle i < n2 {
        int64 nxt = (i + 1) % n2;
        int64 j = 0;
        cycle j < d2 { k2[j] = p2[(i * d2) + j]; v2[j] = p2[(nxt * d2) + j]; j = j + 1; }
        qnmf_v4_store(mh_o, i % 4, k2, v2);
        qnmf_v4_store_routed(mh_n, k2, v2, sk2, 1);
        i = i + 1;
    }
    int64 mh2_o = 0; int64 mh3_o = 0; int64 mh2_n = 0; int64 mh3_n = 0;
    i = 0;
    cycle i < n2 {
        int64 j = 0;
        cycle j < d2 { k2[j] = p2[(i * d2) + j]; j = j + 1; }
        // Orig 2-hop
        int64 h1 = qnmf_v4_query_best_buf(mh_o, k2, p2, n2, 0.2, 0.0, rec2);
        when h1 >= 0 {
            j = 0; cycle j < d2 { cur2[j] = p2[(h1 * d2) + j]; j = j + 1; }
            int64 h2 = qnmf_v4_query_best_buf(mh_o, cur2, p2, n2, 0.2, 0.0, rec2);
            when h2 == ((i + 2) % n2) { mh2_o = mh2_o + 1; }
            when h2 >= 0 {
                j = 0; cycle j < d2 { cur2[j] = p2[(h2 * d2) + j]; j = j + 1; }
                int64 h3 = qnmf_v4_query_best_buf(mh_o, cur2, p2, n2, 0.2, 0.0, rec2);
                when h3 == ((i + 3) % n2) { mh3_o = mh3_o + 1; }
            }
        }
        // 0H Clean-Snap 2-hop & 3-hop
        when qnmf_multihop_recall_clean(mh_n, sk2, p2, n2, k2, 2, rec2, cur2) == ((i + 2) % n2) { mh2_n = mh2_n + 1; }
        when qnmf_multihop_recall_clean(mh_n, sk2, p2, n2, k2, 3, rec2, cur2) == ((i + 3) % n2) { mh3_n = mh3_n + 1; }
        i = i + 1;
    }

    // C. Language Modeling Next-Token Prediction (vocab=8, seq_len=16, pattern: deterministic seed-permuted Markov cycle + noise)
    NativeTransformer tf = tf_new(8, 16, 2, 32, 16, seed);
    NativeMLP mlp_ce = mlp_new(8, 24, 8, seed);
    array<float64> m_dy = _nn_alloc_f64_arr(8);
    array<float64> m_dh = _nn_alloc_f64_arr(24);
    array<float64> m_x = _nn_alloc_f64_arr(8);

    // Build 16-token sequence with structure (t -> (t*3 + seed) % 8)
    array<int64> seq_tok = _q4_alloc_i64_arr(16);
    array<int64> seq_tgt = _q4_alloc_i64_arr(16);
    int64 cur_t = seed % 8;
    i = 0;
    cycle i < 16 {
        seq_tok[i] = cur_t;
        int64 nxt_t = ((cur_t * 3) + 1 + (i % 2)) % 8;
        seq_tgt[i] = nxt_t;
        cur_t = nxt_t;
        i = i + 1;
    }

    float64 tf_loss0 = tf_train_seq_ce(tf, seq_tok, seq_tgt, 16, 0.08);
    float64 mlp_loss0 = 0.0;
    int64 ep = 0;
    cycle ep < 30 {
        tf_train_seq_ce(tf, seq_tok, seq_tgt, 16, 0.08);
        int64 p = 0;
        float64 ml = 0.0;
        cycle p < 16 {
            int64 z = 0; cycle z < 8 { m_x[z] = 0.0; z = z + 1; }
            m_x[seq_tok[p]] = 1.0;
            ml = ml + mlp_train_ce_step_buf(mlp_ce, m_x, seq_tgt[p], 0.08, m_dy, m_dh);
            p = p + 1;
        }
        when ep == 0 { mlp_loss0 = ml / 16.0; }
        ep = ep + 1;
    }
    float64 tf_loss1 = tf_train_seq_ce(tf, seq_tok, seq_tgt, 16, 0.000001);
    int64 tf_lm_acc = 0; int64 mlp_lm_acc = 0;
    tf_forward_seq(tf, seq_tok, 16);
    NativeTransformerScratch tfs = tf.sc;
    array<float64> tf_log = tfs.logits_buf;
    int64 p = 0;
    cycle p < 16 {
        int64 best_tf = 0; float64 bv_tf = tf_log[p * 8];
        int64 vo = 1;
        cycle vo < 8 { when tf_log[(p * 8) + vo] > bv_tf { bv_tf = tf_log[(p * 8) + vo]; best_tf = vo; } vo = vo + 1; }
        when best_tf == seq_tgt[p] { tf_lm_acc = tf_lm_acc + 1; }

        int64 z = 0; cycle z < 8 { m_x[z] = 0.0; z = z + 1; }
        m_x[seq_tok[p]] = 1.0;
        mlp_forward(mlp_ce, m_x);
        array<float64> myp = mlp_ce.y_pred;
        int64 best_m = 0; float64 bv_m = myp[0];
        vo = 1;
        cycle vo < 8 { when myp[vo] > bv_m { bv_m = myp[vo]; best_m = vo; } vo = vo + 1; }
        when best_m == seq_tgt[p] { mlp_lm_acc = mlp_lm_acc + 1; }
        p = p + 1;
    }

    // D. Continual Learning Task-A Retention: Train Task A (tokens 0..3 -> 4..7), then Task B (tokens 4..7 -> 0..3)
    NativeTransformer tf_cl = tf_new(8, 16, 2, 32, 4, seed);
    array<int64> tokA = [0, 1, 2, 3]; array<int64> tgtA = [4, 5, 6, 7];
    array<int64> tokB = [4, 5, 6, 7]; array<int64> tgtB = [0, 1, 2, 3];
    ep = 0; cycle ep < 40 { tf_train_seq_ce(tf_cl, tokA, tgtA, 4, 0.1); ep = ep + 1; }
    ep = 0; cycle ep < 40 { tf_train_seq_ce(tf_cl, tokB, tgtB, 4, 0.1); ep = ep + 1; }
    tf_forward_seq(tf_cl, tokA, 4);
    NativeTransformerScratch tfs_cl = tf_cl.sc;
    array<float64> cl_log = tfs_cl.logits_buf;
    int64 tf_cl_acc = 0;
    p = 0;
    cycle p < 4 {
        int64 b_c = 0; float64 bv_c = cl_log[p * 8];
        int64 vo = 1;
        cycle vo < 8 { when cl_log[(p * 8) + vo] > bv_c { bv_c = cl_log[(p * 8) + vo]; b_c = vo; } vo = vo + 1; }
        when b_c == tgtA[p] { tf_cl_acc = tf_cl_acc + 1; }
        p = p + 1;
    }

    int64 l0_e3 = tf_loss0 * 1000.0;
    int64 l1_e3 = tf_loss1 * 1000.0;
    emit "SEED="; emit seed;
    emit " ret64_o="; emit hit_o64; emit " ret64_n="; emit hit_n64;
    emit " mh2_o="; emit mh2_o; emit " mh2_n="; emit mh2_n;
    emit " mh3_o="; emit mh3_o; emit " mh3_n="; emit mh3_n;
    emit " tf_lm="; emit tf_lm_acc; emit " mlp_lm="; emit mlp_lm_acc;
    emit " tf_l0_e3="; emit l0_e3; emit " tf_l1_e3="; emit l1_e3;
    emit " tf_clA="; emit tf_cl_acc;
    emit "\n";
    yield 0;
}

process run_fused_bench() -> int64 {
    array<float64> da = _q4_alloc_f64_arr(32 * 64);
    array<float64> db = _q4_alloc_f64_arr(64 * 64);
    array<float64> dbi = _q4_alloc_f64_arr(64);
    array<float64> dt1 = _q4_alloc_f64_arr(32 * 64);
    array<float64> dt2 = _q4_alloc_f64_arr(32 * 64);
    array<float64> d_un = _q4_alloc_f64_arr(32 * 64);
    array<float64> d_fu = _q4_alloc_f64_arr(32 * 64);
    array<float64> d_fa = _q4_alloc_f64_arr(32 * 64);
    int64 i = 0;
    cycle i < (32 * 64) { da[i] = ((i % 13) * 0.1) - 0.5; i = i + 1; }
    i = 0;
    cycle i < (64 * 64) { db[i] = ((i % 17) * 0.05) - 0.4; i = i + 1; }
    i = 0;
    cycle i < 64 { dbi[i] = 0.1; i = i + 1; }
    Tensor2D a = tensor2d_from_arr(32, 64, da);
    Tensor2D b = tensor2d_from_arr(64, 64, db);
    Tensor2D bias = tensor2d_from_arr(1, 64, dbi);
    Tensor2D t1 = tensor2d_from_arr(32, 64, dt1);
    Tensor2D t2 = tensor2d_from_arr(32, 64, dt2);
    Tensor2D o_un = tensor2d_from_arr(32, 64, d_un);
    Tensor2D o_fu = tensor2d_from_arr(32, 64, d_fu);
    Tensor2D o_fa = tensor2d_from_arr(32, 64, d_fa);

    int64 t0 = GetTickCount64();
    i = 0; cycle i < 10 { ai_unfused_linear_relu_into(a, b, bias, t1, t2, o_un); i = i + 1; }
    int64 unf_ms = GetTickCount64() - t0;

    t0 = GetTickCount64();
    i = 0; cycle i < 10 { ai_fused_linear_relu_into(a, b, bias, o_fu); i = i + 1; }
    int64 fu_ms = GetTickCount64() - t0;

    t0 = GetTickCount64();
    i = 0; cycle i < 10 { ai_fused_linear_relu_fast_into(a, b, bias, o_fa); i = i + 1; }
    int64 fa_ms = GetTickCount64() - t0;

    float64 max_diff = 0.0;
    i = 0;
    cycle i < (32 * 64) {
        float64 df = d_un[i] - d_fa[i]; when df < 0.0 { df = 0.0 - df; }
        when df > max_diff { max_diff = df; }
        i = i + 1;
    }
    int64 diff_e9 = max_diff * 1000000000.0;
    emit "FUSED_KERNEL unf_ms="; emit unf_ms; emit " fu_ms="; emit fu_ms; emit " fa_ms="; emit fa_ms;
    emit " diff_e9="; emit diff_e9; emit "\n";
    yield 0;
}

process main() -> int64 {
    run_seed(101);
    run_seed(202);
    run_seed(303);
    run_seed(404);
    run_seed(505);
    run_fused_bench();
    yield 0;
}
'@

Write-Host "`nRunning Part 2: 5-Seed Controlled Capability, Learning & Fused Kernel Suite..."
$r2 = Invoke-Ydv "part2_bench" $part2Src
Write-Host $r2.Output
Write-Host "Binary Size: $($r2.ExeBytes) bytes | Total Elapsed: $($r2.ElapsedMs) ms"

