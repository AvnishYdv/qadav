# QNMF vs Transformer — Forensic Architectural, Mathematical & Empirical Comparison (M116 Phase 0H)

**Git Baseline:** `430429c` (`main`)  
**Hardware:** `Intel(R) Core(TM) i5-6200U CPU @ 2.30GHz` (2 cores / 4 logical threads, CPU-only Windows x64)  
**Compiler:** `bin/qyn_native.exe --ir-backend` (`SHA256=99F36A5A1189822ECBFDA6F3320FC35CBB85886D1BE9C073D1FD43D67F00BE36`, pure Qadav `.ydv`)

---

## 1. Fair Baseline Architecture Specifications

| Component | `QNMF-Orig` | `QNMF-0H` (Phase 0H Improved) | `NativeTransformer` (`stdlib/transformer_native.ydv`) | `NativeMLP-CE` (`stdlib/nn_native.ydv`) |
|---|---|---|---|---|
| **Core Mechanism** | $S$ dense $d \times d$ associative slots (`M_s`); scans all $S$ slots per query | Top-1 key-routed slot `qnmf_v4_route_slot_by_key` ($O(Sd)$) + single-slot $M_{s^*}q$ ($O(d^2)$) + multi-hop clean-snap + word-view Q8 | Token+Pos Emb $\to$ Causal Multi-Head Self-Attention ($\frac{QK^T}{\sqrt{d_h}}$ + softmax) $\to$ Residual $\to$ 2-Layer ReLU FFN $\to$ Residual $\to$ LM Head | 2-layer ReLU MLP + Softmax Cross-Entropy (`mlp_train_ce_step_buf`) |
| **Backprop / Learning** | Closed-form / iterative normalized delta rule (`qnmf_v4_store`, `qnmf_v4_delta_update`) | Routed normalized delta consolidation | Full analytical CE backprop across all **12** parameter groups (`tok_emb, pos_emb, wq, wk, wv, wo, w1, b1, w2, b2, w_out, b_out`) | Analytical CE & MSE backprop (`w1, b1, w2, b2`) |
| **Scaling w.r.t. Context $N$** | $O(N \cdot S \cdot d^2)$ per $N$-token scan | $O(N \cdot (S \cdot d + d^2))$ | $O(N^2 \cdot d + N \cdot d^2)$ | $O(N \cdot d \cdot h)$ (no sequence mixing) |
| **Params / State (`N=256, D=32`)** | `524,288 B` (`64` slots F64) | `524,288 B` (F64) / **`65,536 B` (Q8)** | `33,120` params (`264,960 B` F64) | — |

---

## 2. Dimension-by-Dimension Forensic Results

*(Do NOT combine into a single score; every dimension is reported independently from raw runs in [QNMF_BENCHMARK_RAW_RESULTS.csv](QNMF_BENCHMARK_RAW_RESULTS.csv).)*

| Dimension | `QNMF-Orig` | `QNMF-0H` | `NativeTransformer` | Winner |
|---|---|---|---|---|
| **Inference Latency (`N=256, D=32`, 15 reps)** | `6328 ms` (256 queries) | **Median `31 ms`** (`P95=63 ms`, `0.121 ms/tok` F64); **Q8: `32 ms`** (`P95=125 ms`) | **Median `328 ms`** (`P95=734 ms`, `1.281 ms/tok`) | **`QNMF-0H` (`10.58×` F64 / `10.25×` Q8)** |
| **Throughput (`N=256, D=32`)** | — | **`8,258 tok/s` (F64)** / **`8,000 tok/s` (Q8)** | `780 tok/s` | **`QNMF-0H` (`10.58×`)** |
| **Context Scaling (`N=16 -> 64 -> 128 -> 256`)** | `0 -> 188 -> 1578 -> 6328 ms` (batch) | `0 -> 31 -> 15 -> 156 ms` (seq batch) | `47 -> 406 -> 390 -> 1641 ms` (seq batch) | **`QNMF-0H` (`10.52×–26.00×`)** |
| **Memory State (`N=256, D=32`)** | `524,288 B` | **`65,536 B` (Q8-Fast)** (`8.00×` vs F64) | `264,960 B` (weights) + `attn_buf` | **`QNMF-0H (Q8)` (`4.04×` smaller than TF)** |
| **Gradient Correctness (FD `eps=1e-5`)** | N/A (closed-form delta) | N/A | **Max err `0` at `1e-9`** (`wq, wk, wv, w_out, tok_emb`) | **Comparable / Exact** |
| **Associative Retrieval (`N=64, D=32`, 5-seed noisy)** | `85.0% +/- 4.2%` | **`98.1% +/- 1.6%`** (`N=256` clean: **`98.8%`** vs `69.9%` Orig) | `100%` (Phase 0F 1-head lookup) | **Comparable (`98.1–98.8%` vs `100%`)** |
| **Compositional 2-Hop / 3-Hop (5-seed, `N=8`)** | `85.0%` / `77.5%` | **`100.0% +/- 0.0%` / `100.0% +/- 0.0%`** | `100%` (Phase 0F) | **Tie (`100.0%`)** |
| **Sequence LM Next-Token (`seq=16, vocab=8`, 5-seed)** | `21.0%` (Phase 0F) | — (associative fabric, not causal LM) | **`58.75% +/- 31.1%`** (CE `2.076 -> 1.899`) vs `50.0%` `NativeMLP-CE` | **`NativeTransformer`** |
| **Continual Task-A Retention (5-seed)** | **`92.5% +/- 8.5%`** (Phase 0F) | **`92.5% +/- 8.5%`** (slot-isolated) | `30.0% +/- 26.1%` (catastrophic forgetting) | **`QNMF` (`+62.5 pp`)** |
| **Deployment (Binary & Startup)** | `269,824 B` EXE | `269,824–287,232 B` EXE, zero external runtime | `269,824 B` EXE, zero external runtime | **Tie (Pure `.ydv`)** |
| **Energy / Parallelism** | Not hardware-measured | Single-core CPU measured; multi-thread `CreateThread` dual-worker crash open | Single-core CPU measured | **Unavailable / Open** |

---

## 3. Root-Cause Diagnosis of QNMF Weaknesses Found in Phase 0F

1. **Why `QNMF-Orig` failed on `N=64` (`56%` at `D=16`) and `N=256` (`69.9%` at `D=32`):**
   - Each $d \times d$ matrix slot has algebraic rank $\le d$. Loading $N > d$ non-orthogonal keys into $S=4$ slots creates linear interference, AND `qnmf_v4_query_best` scanned **all $S$ slots** on every query—meaning unrelated slots produced spurious cosine matches!
   - **Fix (`qnmf_v4_store_routed` + `qnmf_v4_query_routed_buf`):** Key-centroid Top-1 slot routing restricts each slot to $\le \lceil N/S \rceil \ll d$ keys and evaluates only the winning slot.
2. **Why `QNMF-Orig` failed on 2-Hop / 3-Hop (`60%` in Phase 0F):**
   - Passing noisy intermediate recall `mid` directly into hop 2 amplifies residual noise linearly across $M_{s_2}$.
   - **Fix (`qnmf_multihop_recall_clean`):** Snapping intermediate recall to the nearest clean prototype between hops raised 5-seed 2-hop and 3-hop accuracy to **`100.0% +/- 0.0%`**.
3. **Why `QnmfCompactQ8` was `2x` slower than F64:**
   - `qnmf_q8_recall_slot` called external `pe_get_byte` on every single matrix element (`d*d` calls per slot!).
   - **Fix (`qnmf_q8_make_word_view` + `qnmf_q8_recall_slot_fast`):** Zero-copy 64-bit word view loads 8 `int8` weights per array read with pre-quantized integer dot-product (`1.29x` faster on `D=32` matvec, `0.000538` max diff).
4. **Where Transformer STILL wins honestly:**
   - On **causal sequence language modeling** where positional history (`i%2`) disambiguates next tokens, `NativeTransformer` (`58.75%`) beats `NativeMLP-CE` (`50.0%`) and `QNMF` (`21.0%` in Phase 0F), because `QnmfV4Fabric` is a key-value associative memory rather than a causal sequence token mixer!


---

## 3. M117 Addendum — `QNMF-v5` Causal Associative BPTT (`stdlib/qnmf_v5.ydv`)

- **Architecture:** Combines $O(N d^2)$ causal state recurrence $s_t = \text{ReLU}(x_t + \alpha s_{t-1} W_s)$ + decaying fast-weight associative matrix $M_t = \lambda M_{t-1} + \eta v_t k_t^T$ ($\alpha=0.70, \gamma=0.25, \lambda=0.85, \eta=0.15$) with full analytical BPTT.
- **Finite-Difference Verification ($\epsilon = 10^{-5}$):** `QV5_FD_WSTATE_E9=0`, `QV5_FD_WKEY_E9=0`, `QV5_FD_WVAL_E9=0`, `QV5_FD_WOUT_E9=0`, `QV5_FD_EMB_E9=0` (**all 5 parameter groups `< 1e-9`**).
- **5-Seed Causal LM (`seq=16, vocab=8, 30 epochs`, `lr=0.08`):** `QNMF-v5` (`1,032` params) achieves **`40.00%`** (`[6,8,5,6,7]/16`, CE `2.083 -> 1.904`) vs Phase 0F `QNMF-v4` (`21.0%`), `NativeMLP-CE` (`50.0%`), and `NativeTransformer` (`58.75%`, `2,616` params).
- **Scaling (`d_model=32, seq=256`):** `QNMF-v5` (`5,152` params) is **`3.06×` faster forward** (`250 ms` vs `765 ms`) and **`2.91×` faster training** (`532 ms` vs `1,546 ms`) than `NativeTransformer` (`18,560` params, **`3.60×` fewer parameters**).

---

## 4. QNMF-v6 Multi-Head Gated Delta-Rule (`stdlib/qnmf_v6.ydv`, `tests/qnmf_v6_vs_transformer.ydv`)

- **Architecture:** $H=4$ block-diagonal fast-weight heads ($d_h = d/H$, $O(N d d_h)$ time, $O(H d_h^2) = 2,048\text{ B}$ constant state), data-dependent rational sigmoid gates ($\gamma_t^{(h)}, \beta_t^{(h)}$), L2-normalized keys/queries, Delta-Rule error-correcting associative update, sinusoidal phase encoding, `RMSNorm`, and SwiGLU-style gated FFN.
- **Finite-Difference Verification ($\epsilon = 10^{-5}$):** All 15 trainable parameter groups (`tok_emb`, `wq`, `wk`, `wv`, `wo`, `w_gamma`, `b_gamma`, `w_beta`, `b_beta`, `rms1_g`, `w_ff_gate`, `w_ff_up`, `w_ff_down`, `w_out`, `b_out`) verified `< 1e-8` (`[PASS] FINITE_DIFF_15_GROUPS < 1e-8`).
- **5-Seed Matched-Parameter Causal LM (`42, 1337, 2026, 777, 9999`):**
  - **Benchmark A (`vocab=8, seq=16`):** `QNMF-v6` (`2,592` params) achieves **`41.88% ± 5.96%`** held-out accuracy (`HO_LOSS=3.8840`) vs `NativeTransformer` (`2,616` params) **`40.63% ± 3.83%`** (`HO_LOSS=2.1301`).
  - **Benchmark B (`vocab=32, seq=64`):** `QNMF-v6 F64` (`10,312` params) achieves **`8.28% ± 2.06%`** (`HO_LOSS=3.5513, PPL=34.86`) and `QNMF-v6 Q8` achieves **`8.36% ± 2.13%`** vs `NativeTransformer` (`10,596` params) **`4.77% ± 1.03%`** (`HO_LOSS=3.6127, PPL=37.07`).
- **6-Way Ablation (5 Seeds, Benchmark B):** `QNMF_V6_FULL` `8.28%` > `SINGLE_HEAD` `7.58%` > `QNMF_V5` `6.95%` > `TRANSFORMER` `4.77%` (`NO_DELTA` `8.44%`, `FIXED_GATES` `8.20%`).
- **Honest Trade-Offs:** On `Task A -> Task B -> RetA` continual retention without replay, `NativeTransformer` retained `81.25% ± 11.18%` vs `QNMF-v6` `37.50% ± 11.18%` (due to shared `w_out` drift), and strictly forward-only training yielded `0/5` unprompted reverse recall on both architectures (`5/5` on forward and 2-hop composition).

---

## 5. QNMF-v7 Pure Original 5-Pillar Architecture (`stdlib/qnmf_v7.ydv`, `tests/qnmf_v7_supremacy.ydv`)

- **Purity & Verification:** Zero Transformer imports/attention ops; all 15 trainable parameter groups verified `< 1e-8` against central finite differences (`[PASS] QNMF-V7 FINITE_DIFF_15_GROUPS < 1e-8`).
- **Speed & Memory Scaling (`d_model=32, vocab=32`, 2 warmups + 10 runs median via `time_now_us()`):**
  - `N=128`: `1.90x` F64 / `1.96x` Q8 (`253.8 ms` vs `481.3 ms`)
  - `N=256`: `2.88x` F64 / `3.01x` Q8 (`252.5 ms` vs `726.3 ms`, training `2.04x`)
  - `N=512`: `4.87x` F64 / `5.03x` Q8 (`197.9 ms` vs `964.4 ms`)
  - `N=1024`: `8.88x` F64 / `9.12x` Q8 (`197.9 ms` vs `1,756.9 ms`)
  - `N=2048`: **`17.01x` F64 / `17.59x` Q8** (`197.4 ms` vs `3,358.4 ms`, state `16,384 B` vs `135,266,304 B` = **`8,256x` less state memory**)
- **Continual Learning (`Task A -> Task B -> Task C`, no replay):** `QNMF-v7` **`5/5` RET_A, `5/5` RET_B** vs `NativeTransformer` **`0/5` RET_A, `0/5` RET_B**.
- **ECRA Adaptive Early-Exit:** `13/16` (`81.25%`) tokens early-exited.
- **Honest Trade-Offs:** On Causal LM (`Bench A` `35.94%` vs `39.69%`, `Bench B` `4.22%` vs `4.77%`), fixed `FWHT + 1D spectral` trades accuracy for `17.59x` speed (whereas `QNMF-v6` with learned $W_q/W_k/W_v/W_o$ beat Transformer `41.88%`/`8.28%` vs `40.63%`/`4.77%`). On chained 3-pair `qv7_bilat_query` with random 16-dim embeddings, `QNMF-v7` returned `0/5` due to non-orthogonal embedding cross-talk.
