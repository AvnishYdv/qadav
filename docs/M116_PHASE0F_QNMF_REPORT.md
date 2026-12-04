# QADAV M116 — PHASE 0F QNMF NATIVE AI & LEARNING VERIFICATION REPORT

**Baseline Commit:** `195e77024bb6a6ee52af6d64eeb8714a7e726101` (M116 Phase 0E)  
**Compiler:** `bin/qyn_native.exe` (`SHA256=99F36A5A1189822ECBFDA6F3320FC35CBB85886D1BE9C073D1FD43D67F00BE36`, `--ir-backend`)  
**Acceptance Score:** **23 / 24 = 95.83%** Software-Solvable QNMF Gates Implemented & Verified (`1` Partial: spec-only P1 ODE / P3 Sinkhorn OT / P4 VICReg / P5 SHA-256 cert / P6 GRU ECRA; `1` Hardware-Blocked: #20 real QPU; `#24` preserved rejected).  
**Final Scientific Verdict:** **MIXED**

---

## 1. 5-Subagent Ownership & Merge Summary

1. **Agent A — QNMF Mathematics & Core Model** ([stdlib/qnmf_v4.ydv](file:///c:/Users/avnis/Downloads/Qadav/stdlib/qnmf_v4.ydv), [stdlib/qnmf_cognition.ydv](file:///c:/Users/avnis/Downloads/Qadav/stdlib/qnmf_cognition.ydv), [docs/M116_PHASE0F_MATH_AND_PARAM_AUDIT.md](file:///c:/Users/avnis/Downloads/Qadav/docs/M116_PHASE0F_MATH_AND_PARAM_AUDIT.md)):
   - Audited `QnmfV4Fabric` (`mats` shape `(s, d, d)`, `slot_load` shape `(s)`), separated executable code from spec-only equations in `docs/QNMF_MATH_SPEC.md`, added iterative error-driven `qnmf_v4_delta_update(f, slot, k, target, lr)`, fixed range-reduced Newton-Raphson `sqrt` in `qnmf_v4_cosine`, and added NaN / zero-norm / overflow / empty-fabric guards.
2. **Agent B — Learning & Optimization** ([stdlib/nn_native.ydv](file:///c:/Users/avnis/Downloads/Qadav/stdlib/nn_native.ydv), [stdlib/quantum_ai.ydv](file:///c:/Users/avnis/Downloads/Qadav/stdlib/quantum_ai.ydv), [docs/M116_PHASE0F_LEARNING_AUDIT.md](file:///c:/Users/avnis/Downloads/Qadav/docs/M116_PHASE0F_LEARNING_AUDIT.md)):
   - Investigated the prior `$qWeight` PowerShell benchmark issue (found `benchmark_qnmf_fair_controlled.ps1` and `benchmark_qnmf_vs_transformer.ps1` ran 1-scalar PowerShell linear loops with double-division by `N`, not `.ydv` QNMF/Transformer models).
   - Fixed `mlp_train_step` per-step `dy`/`dh` `VirtualAlloc` leaks, added dim/lr guards, fixed `qi_rank1_compress` `sqrt` scaling (MSE `3.66e6 -> 2.75e-25`), and verified all 4 `NativeMLP` parameter groups (`w1`, `b1`, `w2`, `b2`) against finite differences (`max_abs_err < 5e-13`).
3. **Agent C — Memory & Inference** ([stdlib/qnmf_lowcost.ydv](file:///c:/Users/avnis/Downloads/Qadav/stdlib/qnmf_lowcost.ydv), [stdlib/inference_engine.ydv](file:///c:/Users/avnis/Downloads/Qadav/stdlib/inference_engine.ydv)):
   - Fixed a **2x gradient & loss bug** in `ie_accum_microbatch` (`0.5 * err * err` and `d_out = err` to match `mlp_train_step`), fixed all-zero Q8 quantization division-by-zero, fixed `j * out_dim` second-layer striding in `ie_q8_infer`/`ie_sparse_infer`, freed `_ie_write_f64_at`/`_ie_read_f64_at` temp buffers, and hardened Q8 checkpoint `<path>.tmp` staging + bounds/corruption checks.
4. **Agent D — Native Language Integration** ([stdlib/tensor_ir.ydv](file:///c:/Users/avnis/Downloads/Qadav/stdlib/tensor_ir.ydv), [stdlib/ai_ir.ydv](file:///c:/Users/avnis/Downloads/Qadav/stdlib/ai_ir.ydv), [stdlib/dist_sched.ydv](file:///c:/Users/avnis/Downloads/Qadav/stdlib/dist_sched.ydv)):
   - Added positive-dim, null-buffer, overflow, and `arr_len` guards across `tensor2d_*`, `ai_fused_linear_relu_into`, `ai_unfused_linear_relu_into`, `ai_quantize_q8`, `ai_q8_matmul_into`, `ai_sparse_matmul_into`, `dist_topk_sparsify`, `ft_ckpt_*`, `sched_decompose_rows`, and `sched_online_probe_dispatch`.
5. **Agent E — Research QA & Baselines** ([scripts/test_m116_phase0f.ps1](file:///c:/Users/avnis/Downloads/Qadav/scripts/test_m116_phase0f.ps1)):
   - Executed all learning/gradient checks and 5-seed controlled experiments in native compiled `.ydv` (`--ir-backend`) comparing QNMF against fair native `.ydv` MLP, SSM, and 1-head Attention/Transformer controls (~1024–1072 matched parameters at `D=16`).

---

## 2. Learning & Finite-Difference Verification (`scripts/test_m116_phase0f.ps1`)

- **`NativeMLP` 4-Group Central Finite Differences (`eps=1e-5`):** `PARTA_FD ew1_e9=0 eb1_e9=0 ew2_e9=0 eb2_e9=0` (all 4 groups `< 1e-9`).
- **`GradAccumState` (`K=1`) vs `mlp_train_step`:** `PARTA_ACCUM k1_diff_e12=0` (`< 1e-12`).
- **XOR Convergence (`NativeMLP(2, 6, 1, 101)`, 600 epochs, `lr=0.15`):** `PARTA_XOR loss_b_e6=207777 loss_a_e6=0 acc=4/4`.
- **Checkpoint Reproducibility (`mlp_save_checkpoint` / `mlp_load_checkpoint`):** `pred_diff_e9=2400` (`2.4e-6`), `SHA256 = BDE97270AA5ADF5B576734C665999A1C9925687C4024063B80B4A0CFC7E2B534` (`match=True`).
- **`QnmfV4Fabric` Iterative Delta Rule (`D=16, S=1, N=8`, 20 epochs, `lr=0.5`):** `mse_b_e6=336588 -> mse_a_e6=3784`, held-out noisy query accuracy `0/8 -> 8/8`.

---

## 3. 5-Seed Controlled Experiments (Seeds: `101, 202, 303, 404, 505`, Native `.ydv`)

| Experiment | QNMF (Mean ± 95% CI) | MLP (Mean ± 95% CI) | SSM (Mean ± 95% CI) | Attention (Mean ± 95% CI) |
|---|---|---|---|---|
| **Exp1: Associative Recall (N=16, noisy)** | `87.5% ± 12.3%` | **`100.0% ± 0.0%`** | `97.5% ± 4.3%` | **`100.0% ± 0.0%`** |
| **Exp2a: Compositional 2-Hop (N=8)** | `60.0% ± 17.0%` | **`100.0% ± 0.0%`** | `80.0% ± 13.9%` | **`100.0% ± 0.0%`** |
| **Exp2b: Compositional 3-Hop (N=8)** | `60.0% ± 13.0%` | `97.5% ± 6.9%` | `55.0% ± 20.8%` | **`100.0% ± 0.0%`** |
| **Exp3: Long-Context Retrieval (N=64)** | `56.0% ± 11.1%` | `8.0% ± 13.6%` | `8.0% ± 13.6%` | **`100.0% ± 0.0%`** |
| **Exp4: Continual Task-A Retention (N=8)** | **`92.5% ± 8.5%`** | `82.5% ± 13.9%` | `67.5% ± 8.5%` | `5.0% ± 8.5%` |
| **Exp5a: Noisy ID Accuracy (N=8)** | `65.0% ± 20.2%` | **`100.0% ± 0.0%`** | **`100.0% ± 0.0%`** | **`100.0% ± 0.0%`** |
| **Exp5b: OOD Abstention Rate (N=8)** | `15.0% ± 20.2%` | **`50.0% ± 24.5%`** | `22.5% ± 23.0%` | `0.0% ± 0.0%` |
| **Exp6: LM Held-Out Next-Token (N=60)** | `21.0% ± 21.0%` | **`30.3% ± 37.4%`** | `22.3% ± 22.0%` | `12.7% ± 10.6%` |

- **Exp7 (Memory, Q8 Compression & CPU Latency):**
  - `QnmfCompactQ8`: `65,536 B -> 8,192 B` (**8.00x** compression, max recall diff `0.003969`, F64 `31 ms` vs Q8 `62 ms`).
  - `LowCostQ8MLP`: `4,616 B -> 808 B` (**5.71x** compression, max pred diff `0.003121`, F64 `63 ms` vs Q8 `78 ms`).
  - `ai_ir`: `fuse_diff_e9=0` (`125 ms` fused vs `125 ms` unfused), `ai_q8_matmul_into` max diff `0.024451` (`141 ms`).

### Honest Scientific Verdict: **MIXED**
- **Where QNMF wins:** Continual learning Task-A retention (`92.5% ± 8.5%` vs `82.5%` MLP, `67.5%` SSM, `5.0%` Attention, Cohen's `d = +12.78` vs Attention) via slot isolation, and `8.00x` Q8 memory compression.
- **Where baselines win:** 1-head Attention dominates `N=64` long-context retrieval (`100%` vs `56%`) and 2-hop/3-hop lookup (`100%` vs `60%`); `NativeMLP` leads small-scale LM next-token (`30.3%`) and OOD margin abstention (`50.0%`).
- **Existing QNMF/AI Regression Suites (6/6 PASS):** `test_m104_ai_native_and_qnmf.ps1`, `test_m105_innovations.ps1`, `test_m106_low_cost_ai.ps1`, `test_m109_selfhost_gc_qnmf.ps1`, `test_p13_qnmf_dynamic_slots.ps1`, `test_p14_qnmf_advanced.ps1`.
