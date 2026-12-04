# QNMF & Transformer Mathematical Validation Report (M116 Phase 0H)

**Verification Script:** [test_m116_phase0h_math.ps1](file:///c:/Users/avnis/Downloads/Qadav/scripts/test_m116_phase0h_math.ps1)  
**Regression Script:** [test_m116_phase0f.ps1](file:///c:/Users/avnis/Downloads/Qadav/scripts/test_m116_phase0f.ps1)  
**Compiler:** `bin/qyn_native.exe --ir-backend` (`[IR-BACKEND] fns=67`)

---

## 1. Central Finite-Difference Gradient Verification ($\epsilon = 10^{-5}$)

Formula: $g_{\text{FD}} = \frac{\mathcal{L}(\theta + \epsilon) - \mathcal{L}(\theta - \epsilon)}{2\epsilon}$, compared against analytical SGD update $\Delta\theta / \eta$.

| Model | Loss / Operator | Parameter Group | Scaled Error (`|g_ag - g_fd| * 1e9`) | Max Abs Error | Status |
|---|---|---|---:|---:|---|
| `NativeMLP` | Softmax + Cross-Entropy (`mlp_train_ce_step_buf`) | `w1[0]` | `0` | `< 1e-9` | **PASS** |
| `NativeMLP` | Softmax + Cross-Entropy (`mlp_train_ce_step_buf`) | `b2[0]` | `0` | `< 1e-9` | **PASS** |
| `NativeMLP` | MSE (`mlp_train_step`, Phase 0F) | `w1, b1, w2, b2` | `0, 0, 0, 0` | `< 1e-9` | **PASS** |
| `NativeTransformer` | Causal MHA + FFN + CE (`tf_train_seq_ce`) | `wq[0]` (Query proj) | `0` | `< 1e-9` | **PASS** |
| `NativeTransformer` | Causal MHA + FFN + CE (`tf_train_seq_ce`) | `wk[0]` (Key proj) | `0` | `< 1e-9` | **PASS** |
| `NativeTransformer` | Causal MHA + FFN + CE (`tf_train_seq_ce`) | `wv[0]` (Value proj) | `0` | `< 1e-9` | **PASS** |
| `NativeTransformer` | Causal MHA + FFN + CE (`tf_train_seq_ce`) | `w_out[0]` (LM head) | `0` | `< 1e-9` | **PASS** |
| `NativeTransformer` | Causal MHA + FFN + CE (`tf_train_seq_ce`) | `tok_emb[8]` (Embedding) | `0` | `< 1e-9` | **PASS** |

*Note on Bug Caught by FD:* Initial `_tf_bwd_head`, `_tf_bwd_ffn_wo`, and `_tf_bwd_qkv` updated weights inside the `t` loop, causing `t >= 1` backprop to read modified weights (`TF_FD_WV_E9 = 323214`). Splitting each into 2 passes (compute all gradients across `t = 0..seq_len-1` first, then update weights) reduced all FD errors to **`0` (`< 1e-9`)**.

---

## 2. Operator & Quantization Numerical Parity

| Operator | Reference | Max Abs Diff | Status |
|---|---|---:|---|
| `qnmf_q8_recall_slot_fast` | `qnmf_q8_recall_slot` | `0.000538` (`538439 e-9`) | **PASS** (query quantized to int8) |
| `ai_fused_linear_relu_fast_into` (`ikj`) | `ai_unfused_linear_relu_into` | `0.0` (`diff_e9=0`) | **PASS** (exact F64 parity) |

---

## 3. Parameter Update Verification

- `NativeTransformer` 5-seed LM training (`30` epochs, `lr=0.08`): CE loss drops `2.076 -> 1.899` (mean across 5 seeds), and all 12 parameter groups (`tok_emb, pos_emb, wq, wk, wv, wo, w1, b1, w2, b2, w_out, b_out`) participate in the forward/backward pass and receive non-zero updates verified by FD.
- `QnmfV4Fabric`: `qnmf_v4_delta_update` reduces noisy MSE `0.336588 -> 0.003784` (`0/8 -> 8/8`).


---

## 4. M117 `QNMF-v5` BPTT Finite-Difference Verification ($\epsilon = 10^{-5}$)

| Model | Loss / Operator | Parameter Group | Scaled Error (`* 1e9`) | Max Abs Error | Status |
|---|---|---|---:|---:|---|
| `QnmfV5Model` | Causal State + Fast-Weight CE BPTT (`qv5_train_seq_ce`) | `w_state[0]` | `0` | `< 1e-9` | **PASS** |
| `QnmfV5Model` | Causal State + Fast-Weight CE BPTT (`qv5_train_seq_ce`) | `w_key[0]` | `0` | `< 1e-9` | **PASS** |
| `QnmfV5Model` | Causal State + Fast-Weight CE BPTT (`qv5_train_seq_ce`) | `w_val[0]` | `0` | `< 1e-9` | **PASS** |
| `QnmfV5Model` | Causal State + Fast-Weight CE BPTT (`qv5_train_seq_ce`) | `w_out[0]` | `0` | `< 1e-9` | **PASS** |
| `QnmfV5Model` | Causal State + Fast-Weight CE BPTT (`qv5_train_seq_ce`) | `tok_emb[8]` | `0` | `< 1e-9` | **PASS** |
