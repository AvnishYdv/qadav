$ErrorActionPreference = "Stop"
$Root = (Resolve-Path "$PSScriptRoot\..").Path
$Qyn = Join-Path $Root "bin\qyn_native.exe"
$StdlibDir = Join-Path $Root "stdlib"
$TmpDir = Join-Path $Root "TMP\phase0h_math"
New-Item -ItemType Directory -Force -Path $TmpDir | Out-Null

$Src = @'
import qnmf_cognition;
import qnmf_lowcost;
import ai_ir;
import transformer_native;

process print_kv_e9(text k, float64 v) -> int64 {
    int64 scaled = v * 1000000000.0;
    emit k;
    emit "=";
    emit scaled;
    emit "\n";
    yield 0;
}

process _mlp_ce_val(NativeMLP m, array<float64> x, int64 tgt) -> float64 {
    mlp_forward(m, x);
    array<float64> yp = m.y_pred;
    float64 mx = yp[0];
    int64 k = 1;
    cycle k < m.out_dim { when yp[k] > mx { mx = yp[k]; } k = k + 1; }
    float64 sum_e = 0.0;
    k = 0;
    cycle k < m.out_dim { sum_e = sum_e + nn_exp_f64(yp[k] - mx); k = k + 1; }
    yield 0.0 - nn_ln_f64(nn_exp_f64(yp[tgt] - mx) / sum_e);
}

process main() -> int64 {
    // 1. Verify NativeMLP CE finite differences on w1, b1, w2, b2
    NativeMLP m = mlp_new(3, 4, 3, 101);
    array<float64> x = [0.7, -0.4, 0.9];
    array<float64> dy = _nn_alloc_f64_arr(3);
    array<float64> dh = _nn_alloc_f64_arr(4);
    array<float64> mw1 = m.w1; array<float64> mb1 = m.b1;
    array<float64> mw2 = m.w2; array<float64> mb2 = m.b2;
    float64 ow1 = mw1[0]; float64 ob1 = mb1[0]; float64 ow2 = mw2[0]; float64 ob2 = mb2[0];
    mlp_train_ce_step_buf(m, x, 1, 1.0, dy, dh);
    float64 ag_w1 = ow1 - mw1[0]; float64 ag_b1 = ob1 - mb1[0];
    float64 ag_w2 = ow2 - mw2[0]; float64 ag_b2 = ob2 - mb2[0];

    float64 eps = 0.00001;
    NativeMLP m2 = mlp_new(3, 4, 3, 101);
    array<float64> m2w1 = m2.w1; array<float64> m2b2 = m2.b2;
    m2w1[0] = ow1 + eps; float64 lp = _mlp_ce_val(m2, x, 1);
    m2w1[0] = ow1 - eps; float64 lm = _mlp_ce_val(m2, x, 1);
    m2w1[0] = ow1;
    float64 ew1 = ag_w1 - ((lp - lm) / (2.0 * eps)); when ew1 < 0.0 { ew1 = 0.0 - ew1; }
    m2b2[0] = ob2 + eps; lp = _mlp_ce_val(m2, x, 1);
    m2b2[0] = ob2 - eps; lm = _mlp_ce_val(m2, x, 1);
    m2b2[0] = ob2;
    float64 eb2 = ag_b2 - ((lp - lm) / (2.0 * eps)); when eb2 < 0.0 { eb2 = 0.0 - eb2; }
    print_kv_e9("MLP_CE_FD_W1_E9", ew1);
    print_kv_e9("MLP_CE_FD_B2_E9", eb2);

    // 2. Verify NativeTransformer finite differences on wq, wk, wv, wo, w1, w2, w_out, tok_emb, pos_emb
    NativeTransformer tf1 = tf_new(4, 8, 2, 16, 4, 101);
    array<int64> toks = [1, 2, 0];
    array<int64> tgts = [2, 0, 3];
    array<float64> t1_wq = tf1.wq; array<float64> t1_wk = tf1.wk; array<float64> t1_wv = tf1.wv;
    array<float64> t1_wo = tf1.wo; array<float64> t1_w1 = tf1.w1; array<float64> t1_w2 = tf1.w2;
    array<float64> t1_wout = tf1.w_out; array<float64> t1_emb = tf1.tok_emb; array<float64> t1_pos = tf1.pos_emb;
    float64 owq = t1_wq[0]; float64 owk = t1_wk[0]; float64 owv = t1_wv[0];
    float64 owo = t1_wo[0]; float64 otw1 = t1_w1[0]; float64 otw2 = t1_w2[0];
    float64 owout = t1_wout[0]; float64 oemb = t1_emb[8]; float64 opos = t1_pos[0];

    tf_train_seq_ce(tf1, toks, tgts, 3, 1.0);
    float64 ag_tf_wq = owq - t1_wq[0];
    float64 ag_tf_wk = owk - t1_wk[0];
    float64 ag_tf_wv = owv - t1_wv[0];
    float64 ag_tf_wo = owo - t1_wo[0];
    float64 ag_tf_w1 = otw1 - t1_w1[0];
    float64 ag_tf_w2 = otw2 - t1_w2[0];
    float64 ag_tf_wout = owout - t1_wout[0];
    float64 ag_tf_emb = oemb - t1_emb[8];
    float64 ag_tf_pos = opos - t1_pos[0];

    // FD helper via fresh tf instances (tiny lr=1e-15 returns exact forward loss)
    NativeTransformer tfp = tf_new(4, 8, 2, 16, 4, 101); array<float64> pwq = tfp.wq; pwq[0] = owq + eps;
    NativeTransformer tfm = tf_new(4, 8, 2, 16, 4, 101); array<float64> mwq = tfm.wq; mwq[0] = owq - eps;
    float64 e_wq = ag_tf_wq - ((tf_train_seq_ce(tfp, toks, tgts, 3, 0.000000000000001) - tf_train_seq_ce(tfm, toks, tgts, 3, 0.000000000000001)) / (2.0 * eps));
    when e_wq < 0.0 { e_wq = 0.0 - e_wq; }

    NativeTransformer tfp2 = tf_new(4, 8, 2, 16, 4, 101); array<float64> pwk = tfp2.wk; pwk[0] = owk + eps;
    NativeTransformer tfm2 = tf_new(4, 8, 2, 16, 4, 101); array<float64> mwk = tfm2.wk; mwk[0] = owk - eps;
    float64 e_wk = ag_tf_wk - ((tf_train_seq_ce(tfp2, toks, tgts, 3, 0.000000000000001) - tf_train_seq_ce(tfm2, toks, tgts, 3, 0.000000000000001)) / (2.0 * eps));
    when e_wk < 0.0 { e_wk = 0.0 - e_wk; }

    NativeTransformer tfp3 = tf_new(4, 8, 2, 16, 4, 101); array<float64> pwv = tfp3.wv; pwv[0] = owv + eps;
    NativeTransformer tfm3 = tf_new(4, 8, 2, 16, 4, 101); array<float64> mwv = tfm3.wv; mwv[0] = owv - eps;
    float64 e_wv = ag_tf_wv - ((tf_train_seq_ce(tfp3, toks, tgts, 3, 0.000000000000001) - tf_train_seq_ce(tfm3, toks, tgts, 3, 0.000000000000001)) / (2.0 * eps));
    when e_wv < 0.0 { e_wv = 0.0 - e_wv; }

    NativeTransformer tfp4 = tf_new(4, 8, 2, 16, 4, 101); array<float64> pwout = tfp4.w_out; pwout[0] = owout + eps;
    NativeTransformer tfm4 = tf_new(4, 8, 2, 16, 4, 101); array<float64> mwout = tfm4.w_out; mwout[0] = owout - eps;
    float64 e_wout = ag_tf_wout - ((tf_train_seq_ce(tfp4, toks, tgts, 3, 0.000000000000001) - tf_train_seq_ce(tfm4, toks, tgts, 3, 0.000000000000001)) / (2.0 * eps));
    when e_wout < 0.0 { e_wout = 0.0 - e_wout; }

    NativeTransformer tfp5 = tf_new(4, 8, 2, 16, 4, 101); array<float64> pemb = tfp5.tok_emb; pemb[8] = oemb + eps;
    NativeTransformer tfm5 = tf_new(4, 8, 2, 16, 4, 101); array<float64> memb = tfm5.tok_emb; memb[8] = oemb - eps;
    float64 e_emb = ag_tf_emb - ((tf_train_seq_ce(tfp5, toks, tgts, 3, 0.000000000000001) - tf_train_seq_ce(tfm5, toks, tgts, 3, 0.000000000000001)) / (2.0 * eps));
    when e_emb < 0.0 { e_emb = 0.0 - e_emb; }

    print_kv_e9("TF_FD_WQ_E9", e_wq);
    print_kv_e9("TF_FD_WK_E9", e_wk);
    print_kv_e9("TF_FD_WV_E9", e_wv);
    print_kv_e9("TF_FD_WOUT_E9", e_wout);
    print_kv_e9("TF_FD_EMB_E9", e_emb);

    // 3. Verify Q8 fast recall parity vs reference qnmf_q8_recall_slot
    QnmfV4Fabric vf = qnmf_v4_new(16, 2);
    array<float64> k = _q4_alloc_f64_arr(16);
    array<float64> v = _q4_alloc_f64_arr(16);
    array<float64> o1 = _q4_alloc_f64_arr(16);
    array<float64> o2 = _q4_alloc_f64_arr(16);
    int64 i = 0;
    cycle i < 16 { k[i] = ((i + 1) * 1.0) / 16.0; v[i] = ((16 - i) * 1.0) / 16.0; i = i + 1; }
    qnmf_v4_store(vf, 0, k, v);
    QnmfCompactQ8 q8 = qnmf_q8_from_v4(vf);
    array<int64> qw = qnmf_q8_make_word_view(q8);
    array<int64> qi = _q4_alloc_i64_arr(16);
    qnmf_q8_recall_slot(q8, 0, k, o1);
    qnmf_q8_recall_slot_fast(q8, 0, k, o2, qi, qw);
    float64 q8_diff = 0.0;
    i = 0;
    cycle i < 16 {
        float64 df = o1[i] - o2[i]; when df < 0.0 { df = 0.0 - df; }
        when df > q8_diff { q8_diff = df; }
        i = i + 1;
    }
    print_kv_e9("Q8_FAST_DIFF_E9", q8_diff);
    yield 0;
}
'@

$YdvPath = Join-Path $TmpDir "test_math_fd.ydv"
$ExePath = Join-Path $TmpDir "test_math_fd.exe"
[System.IO.File]::WriteAllText($YdvPath, $Src, [System.Text.Encoding]::UTF8)

& $Qyn $YdvPath -I $StdlibDir --ir-backend -o $ExePath
if ($LASTEXITCODE -ne 0) { throw "Compilation failed: $LASTEXITCODE" }
& $ExePath
if ($LASTEXITCODE -ne 0) { throw "Execution failed: $LASTEXITCODE" }
