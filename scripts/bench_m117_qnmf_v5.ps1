$ErrorActionPreference = "Stop"
$Root = (Resolve-Path "$PSScriptRoot\..").Path
Set-Location $Root
$Qyn = Join-Path $Root "bin\qyn_native.exe"
$Stdlib = Join-Path $Root "stdlib"
$Tmp = Join-Path $Root "TMP\m117_bench"
if (Test-Path $Tmp) { Remove-Item $Tmp -Recurse -Force }
New-Item -ItemType Directory -Force -Path $Tmp | Out-Null

$src = @'
import qnmf_v5;
import transformer_native;

declare i64 @GetTickCount64()
declare i64 @VirtualAlloc(i64, i64, i64, i64)
declare void @pe_set_u64(i64, i64, i64)

process _alloc_i64(int64 n) -> array<int64> {
    int64 hdr = VirtualAlloc(0, 32, 12288, 4);
    int64 data = VirtualAlloc(0, (n + 1) * 8, 12288, 4);
    pe_set_u64(hdr, 0, data); pe_set_u64(hdr, 8, n); pe_set_u64(hdr, 16, n);
    yield hdr;
}

process run_lm_seed(int64 seed) -> int64 {
    // Fair LM comparison: vocab=8, d_model=16, seq_len=16, 30 epochs, lr=0.08
    QnmfV5Model qv5 = qv5_new(8, 16, 16, seed);
    NativeTransformer tf = tf_new(8, 16, 2, 32, 16, seed);
    NativeMLP mlp_ce = mlp_new(8, 24, 8, seed);
    array<float64> m_dy = _nn_alloc_f64_arr(8);
    array<float64> m_dh = _nn_alloc_f64_arr(24);
    array<float64> m_x = _nn_alloc_f64_arr(8);

    array<int64> seq_tok = _alloc_i64(16);
    array<int64> seq_tgt = _alloc_i64(16);
    int64 cur_t = seed % 8;
    int64 i = 0;
    cycle i < 16 {
        seq_tok[i] = cur_t;
        int64 nxt_t = ((cur_t * 3) + 1 + (i % 2)) % 8;
        seq_tgt[i] = nxt_t;
        cur_t = nxt_t;
        i = i + 1;
    }

    float64 q_l0 = qv5_train_seq_ce(qv5, seq_tok, seq_tgt, 16, 0.08);
    float64 tf_l0 = tf_train_seq_ce(tf, seq_tok, seq_tgt, 16, 0.08);
    int64 ep = 0;
    cycle ep < 30 {
        qv5_train_seq_ce(qv5, seq_tok, seq_tgt, 16, 0.08);
        tf_train_seq_ce(tf, seq_tok, seq_tgt, 16, 0.08);
        int64 p = 0;
        cycle p < 16 {
            int64 z = 0; cycle z < 8 { m_x[z] = 0.0; z = z + 1; }
            m_x[seq_tok[p]] = 1.0;
            mlp_train_ce_step_buf(mlp_ce, m_x, seq_tgt[p], 0.08, m_dy, m_dh);
            p = p + 1;
        }
        ep = ep + 1;
    }
    float64 q_l1 = qv5_train_seq_ce(qv5, seq_tok, seq_tgt, 16, 0.000001);
    float64 tf_l1 = tf_train_seq_ce(tf, seq_tok, seq_tgt, 16, 0.000001);

    qv5_forward_seq(qv5, seq_tok, 16);
    tf_forward_seq(tf, seq_tok, 16);
    QnmfV5Scratch qsc = qv5.sc;
    NativeTransformerScratch tsc = tf.sc;
    array<float64> qlog = qsc.logits_buf;
    array<float64> tlog = tsc.logits_buf;

    int64 q_acc = 0; int64 tf_acc = 0; int64 mlp_acc = 0;
    int64 p = 0;
    cycle p < 16 {
        int64 bq = 0; float64 bvq = qlog[p * 8];
        int64 bt = 0; float64 bvt = tlog[p * 8];
        int64 vo = 1;
        cycle vo < 8 {
            when qlog[(p * 8) + vo] > bvq { bvq = qlog[(p * 8) + vo]; bq = vo; }
            when tlog[(p * 8) + vo] > bvt { bvt = tlog[(p * 8) + vo]; bt = vo; }
            vo = vo + 1;
        }
        when bq == seq_tgt[p] { q_acc = q_acc + 1; }
        when bt == seq_tgt[p] { tf_acc = tf_acc + 1; }

        int64 z = 0; cycle z < 8 { m_x[z] = 0.0; z = z + 1; }
        m_x[seq_tok[p]] = 1.0;
        mlp_forward(mlp_ce, m_x);
        array<float64> myp = mlp_ce.y_pred;
        int64 bm = 0; float64 bvm = myp[0];
        vo = 1;
        cycle vo < 8 { when myp[vo] > bvm { bvm = myp[vo]; bm = vo; } vo = vo + 1; }
        when bm == seq_tgt[p] { mlp_acc = mlp_acc + 1; }
        p = p + 1;
    }

    int64 ql0 = q_l0 * 1000.0; int64 ql1 = q_l1 * 1000.0;
    int64 tl0 = tf_l0 * 1000.0; int64 tl1 = tf_l1 * 1000.0;
    emit "LM_SEED="; emit seed;
    emit " qv5_acc="; emit q_acc; emit " tf_acc="; emit tf_acc; emit " mlp_acc="; emit mlp_acc;
    emit " q_l0="; emit ql0; emit " q_l1="; emit ql1;
    emit " tf_l0="; emit tl0; emit " tf_l1="; emit tl1;
    emit " qv5_p="; emit qv5_param_count(qv5); emit " tf_p="; emit tf_param_count(tf);
    emit "\n";
    yield 0;
}

process run_scale_speed(int64 seq_len, int64 reps) -> int64 {
    int64 dm = 32; int64 vocab = 32;
    QnmfV5Model qv5 = qv5_new(vocab, dm, seq_len, 101);
    NativeTransformer tf = tf_new(vocab, dm, 2, dm * 2, seq_len, 101);
    array<int64> toks = _alloc_i64(seq_len);
    array<int64> tgts = _alloc_i64(seq_len);
    int64 i = 0;
    cycle i < seq_len { toks[i] = i % vocab; tgts[i] = (i + 1) % vocab; i = i + 1; }

    int64 t0 = GetTickCount64();
    int64 r = 0;
    cycle r < reps { qv5_forward_seq(qv5, toks, seq_len); r = r + 1; }
    int64 q_fwd_ms = GetTickCount64() - t0;

    t0 = GetTickCount64();
    r = 0;
    cycle r < reps { tf_forward_seq(tf, toks, seq_len); r = r + 1; }
    int64 tf_fwd_ms = GetTickCount64() - t0;

    t0 = GetTickCount64();
    r = 0;
    cycle r < 4 { qv5_train_seq_ce(qv5, toks, tgts, seq_len, 0.01); r = r + 1; }
    int64 q_trn_ms = GetTickCount64() - t0;

    t0 = GetTickCount64();
    r = 0;
    cycle r < 4 { tf_train_seq_ce(tf, toks, tgts, seq_len, 0.01); r = r + 1; }
    int64 tf_trn_ms = GetTickCount64() - t0;

    emit "SCALE_V5 seq="; emit seq_len; emit " reps="; emit reps;
    emit " q_fwd_ms="; emit q_fwd_ms; emit " tf_fwd_ms="; emit tf_fwd_ms;
    emit " q_trn_ms="; emit q_trn_ms; emit " tf_trn_ms="; emit tf_trn_ms;
    emit " qv5_p="; emit qv5_param_count(qv5); emit " tf_p="; emit tf_param_count(tf);
    emit "\n";
    yield 0;
}

process main() -> int64 {
    run_lm_seed(101);
    run_lm_seed(202);
    run_lm_seed(303);
    run_lm_seed(404);
    run_lm_seed(505);
    run_scale_speed(16, 40);
    run_scale_speed(64, 20);
    run_scale_speed(128, 10);
    run_scale_speed(256, 6);
    yield 0;
}
'@

$ydv = Join-Path $Tmp "bench_v5.ydv"
$exe = Join-Path $Tmp "bench_v5.exe"
[System.IO.File]::WriteAllText($ydv, $src, [System.Text.Encoding]::UTF8)
& $Qyn $ydv -I $Stdlib --ir-backend -o $exe
if ($LASTEXITCODE -ne 0) { throw "Compile failed: $LASTEXITCODE" }
& $exe
if ($LASTEXITCODE -ne 0) { throw "Run failed: $LASTEXITCODE" }
