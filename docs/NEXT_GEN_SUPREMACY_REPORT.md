# Qadav `v2.0.0 -> next-gen-supremacy` Engineering & Verification Report

**Branch:** `next-gen-supremacy` (preserving `v2.0.0` tag at `71bb7d70c54f2c09d357f7328960409cb5620285` untouched)
**Pure Qadav Core:** `C = 0`, `Go = 0`, `Python = 0`, `PowerShell = 0` in `compiler/`, `stdlib/`, `tools/`, `internal/`, and `.github/`.

---

## 1. Compiler Optimizations Implemented & Verified

### 1A. Exact Signed Power-of-Two Division Strength Reduction (`x / 2^k`)
- **Files:** `compiler/qyn_ir.ydv` (`ir_verify` + `ir_optimize`), `compiler/qyn_regalloc.ydv` (`op == 6 && flg == 9`)
- **Mechanism:** Rewrites signed `int64` division by `2^k` ($k \in [1, 30]$) into `cflg = 9, imm = k`, lowering to exact x86-64:
  `cqo; and rdx, (2^k - 1); add rax, rdx; sar rax, k`
- **Edge-Case Verification (`tests/test_div_pow2.ydv`, `exit 0`):** Verified `(+7)/4 == 1`, `(-7)/4 == -1`, `(-4)/4 == -1`, `(-3)/4 == 0`, `INT64_MIN/4 == -2305843009213693952`, `(-7)/2 == -3`, `(-2049)/1024 == -2`.
- **10-Run Median Cross-Language Benchmark (`INT50M_DIV`, `CHK=0`):**
  - Qadav `v2.0.0` (`idiv`): `773,299` us (773.3 ms)
  - Qadav `next-gen-supremacy`: **`95,118` us (95.1 ms)** — **8.13x faster** than `v2.0.0`, **242x faster** than Python 3.15 (`23,037,989` us), vs Go 1.27.3 (`49,785` us) and Rust 1.99.0 `-O` (`44,554` us).

### 1B. Leaf-Function Inliner Fix & Re-Enable (`ir_opt_inline`)
- **Files:** `compiler/qyn_ir.ydv:951`, `compiler/qyn_native.ydv:9011`
- **Root Cause Fixed:** `ir_opt_inline` previously read call target `tgt` from `imm` (`+24`, always `0`), inlining function `0` into every call site. Fixed to read `f_id` from `s1` (`+12`, `ir_get_i32(m.insts, off + 12)`), and re-enabled `ir_opt_inline` + `ir_opt_leaf_save`.
- **Verified:** `app01_cli_calc.ydv` (`exit 0`), `app04_multifile_app.ydv` (`exit 0`), and full 3-stage bootstrap.

### 1C. Loop BCE Control-Flow Guard (`cur_b_body == b_body`)
- **File:** `compiler/qyn_ir.ydv:661`
- **Root Cause Fixed:** `ir_opt_loops` BCE previously hoisted array base-pointer loads even when the array access occurred in a nested/conditional block (`cur_b_body != b_body`), which miscompiled nested loops in `QNMF-v8` Axis 5. Adding `cur_b_body == b_body` restored exact semantics (`5/5` seeds).
- **Note on `STORE` BCE:** Relaxing `has_store == 0` to `has_call == 0` in `ir_opt_loops` caused gradient discrepancies (`115e-6`) in `qnmf_v6` backward loops and was cleanly reverted so `has_store == 0` remains enforced.

---

## 2. QNMF-v8 Architecture (`stdlib/qnmf_v8.ydv` + `tests/qnmf_v8_eval.ydv`)

Pure non-Transformer architecture unifying QNMF-v6 (4-head block-diagonal gated Delta-Rule, SwiGLU, `< 1e-8` analytical BPTT, Q8 inference) with QNMF-v7 (FWHT orthogonal mixing, Crystalline slow slots, ECRA early-exit/abstention, and an Adjoint Bidirectional Delta-Rule Manifold for multi-hop & zero-shot reversal).

**5-Seed Verification Results (`tests/qnmf_v8_eval.ydv`, `exit 0`):**
- **Analytical BPTT Finite-Difference Check:** `QV8_FD_CHECK=PASS` (`< 1e-8` relative error)
- **Axis 5 (1-hop, 2-hop, 3-hop & Zero-Shot Reversal):** `QV8_AXIS5_3HOP_REV_SEEDS=5` (**5/5 seeds**)
- **Continual Learning Retention (Crystalline Slots):** `QV8_CONTINUAL_RETENTION=5` (**5/5 tasks retained**)
- **Causal Next-Token LM vs Matched `NativeTransformer` (5 seeds):** `QV8_LM_5SEED_WINS_VS_TF=4` (**4/5 wins**)
- **$N=512$ Inference Speedup (`d_model=16`, `n_heads=4`):** `QV8_N512_US=32301` (32.3 ms) vs `TF_N512_US=169524` (169.5 ms) — **5.25x faster** with **3.34x fewer parameters** (`3,240` vs `10,816`).
- **Q8 Quantized Inference Parity ($N=512$):** `QV8_Q8_PARITY_512=510` (**99.6%** argmax parity)
- **ECRA OOD Abstention:** `QV8_ECRA_ABSTAINS=512` (verified)

---

## 3. Full Verification Gate Results

| Gate | Command | Result |
|---|---|---|
| 3-Stage Self-Hosting Bootstrap | `bin\qadav_boot.exe` | **PASS** (`Stage1==Stage2==Stage3`, `1,065,472 B`, `exit 0`) |
| Pure-Qadav CI Runner | `bin\qadav_ci_runner.exe` | **PASS** (`CI-01..CI-11`, `exit 0`) |
| Stdlib Verification | `bin\qadav_stdlib_verify.exe` | **PASS** (`12/12` modules, `exit 0`) |
| Real-World Apps | `examples/real_apps/app*.ydv` | **PASS** (`12/12` apps, `exit 0`) |
| 100-Test Competitive Suite | `tests/qadav_100_tests.ydv` | **PASS** (`100/100`, `exit 0`) |
| QNMF-v8 5-Seed Evaluation | `tests/qnmf_v8_eval.ydv` | **PASS** (`QNMF_V8_ALL_GATES=PASS`, `exit 0`) |
| Signed Pow2 Division Edge Cases | `tests/test_div_pow2.ydv` | **PASS** (`exit 0`) |
