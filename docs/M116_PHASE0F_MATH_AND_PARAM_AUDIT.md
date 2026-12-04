# Qadav M116 Phase 0F — QNMF Mathematics & Parameter Audit

**Scope:** `stdlib/qnmf_v4.ydv`, `stdlib/qnmf_cognition.ydv`, `docs/QNMF_MATH_SPEC.md`, `docs/QNMF_PRIOR_ART_AUDIT.md`, `docs/QNMF_ABLATION_RESULTS.md`.

---

## 1. Executable Code vs. Specification-Only Equations

| QNMF Pillar / Concept | Status in `QNMF_MATH_SPEC.md` | Status in `stdlib/qnmf_v4.ydv` & `stdlib/qnmf_cognition.ydv` | Gap / Discrepancy |
| :--- | :--- | :--- | :--- |
| **P1: Causal State Dynamics** ($\Phi(x_t)$, $\Lambda_t$, $S_{t+1}$) | Full continuous-to-discrete ODE, bilateral symmetry $\text{Sym}(W_a x \otimes W_b x)$, spectral regularizer | **Spec-only** in stdlib (`qnmf_v4.ydv` / `qnmf_cognition.ydv` have no $S_t$ recurrence or $\Lambda_t$ decay) | Not implemented in `.ydv` QNMF modules (only evaluated via C checkpoints in `QNMF_ABLATION_RESULTS.md`). |
| **P2: Multi-Timescale Memory** ($M_s, M_w, M_l$, `Revoke`) | Ring buffer $M_s$, plastic $M_w$ with surprise gating $\sigma_t$, crystalline $M_l$ with $O(1)$ `Revoke` | **Partially implemented** as slotted linear associative matrices $M_{\text{slot}} \in \mathbb{R}^{d \times d}$ in `QnmfV4Fabric` | No $M_s$/$M_w$/$M_l$ 3-tier hierarchy, no surprise gate $\sigma_t$, no `Revoke(h_k)` operator in `qnmf_v4.ydv`. `qnmf_multiscale_recall` does a 2-stage coarse/fine dot-product scan over `keys_flat`. |
| **P3: Sinkhorn Optimal Transport Routing** | Batch Sinkhorn-Knopp $\Pi(u, v)$ over $K$ experts | **Spec-only** in stdlib | `qnmf_v4_select_slot` uses greedy min-load (`argmin(slot_load)`), not Sinkhorn OT. |
| **P4: Predictive Latent World Model** | Latent rollout $\hat{z}_{t+k} = T_\omega^{(k)}(z_t, a)$ with VICReg loss | **Partially approximated** by `skill_compose_macro` (2-hop slot chaining) | No learned latent vector field $\mathcal{F}_\omega$ or VICReg loss in `qnmf_cognition.ydv`. |
| **P5: Evidence-Guided Reasoning** | Cryptographic SHA-256 certificates $\kappa_t$, Bayesian calibration, `DECOHERE` | **Margin abstention only** (`qnmf_v4_query_best` min similarity + margin; `nn_adaptive_infer` hidden-activation threshold) | No SHA-256 certificate emission or ECE calibration in `qnmf_v4.ydv` / `qnmf_cognition.ydv`. |
| **P6: Adaptive Compute Controller (ECRA)** | $\text{GRU}_\psi$ ponder budget $B_t$, ACT halting $p_{\text{halt}}$ | **Threshold early-exit only** in `nn_adaptive_infer` (`max_h < tau_low -> -1`) | Single-layer ReLU max-activation gate rather than recurrent GRU ponder loop. |

---

## 2. Associative Memory vs. Trainable Parameters

### 2.1 `QnmfV4Fabric` (`stdlib/qnmf_v4.ydv`)
`QnmfV4Fabric` is a **slotted linear associative memory** (outer-product / Widrow-Hoff matrix store), **not** a gradient-trained neural network with separate `keys`/`vals` tables:

- **Actual Fields & Shapes:**
  - `dim: int64` ($d$) — key/value vector dimension.
  - `num_slots: int64` ($s$) — number of independent associative matrix slots.
  - `mats: array<float64>` — flat buffer of shape $(s, d, d)$ storing $s$ matrices $M_0, \dots, M_{s-1} \in \mathbb{R}^{d \times d}$.
  - `slot_load: array<int64>` — shape $(s)$, write/update counter per slot (used for load-balanced routing and active-slot filtering).
  - `total_hits: int64` — scalar recall counter incremented by `qnmf_v4_recall_slot`.

- **Fixed One-Shot Store vs. Iterative Delta-Rule Learning:**
  - `qnmf_v4_store(f, slot, k, v)` performs **one-shot Gram-Schmidt / Widrow-Hoff projection** ($\eta = 1.0$):
    $$M_{\text{slot}} \leftarrow M_{\text{slot}} + \frac{(v - M_{\text{slot}} k)\, k^\top}{\|k\|_2^2}$$
    For orthogonal keys, recall $M_{\text{slot}} k = v$ is exact in one step; for non-orthogonal keys in the same slot, $\eta = 1.0$ overwrites prior correlated associations.
  - `qnmf_v4_delta_update(f, slot, k, target, lr)` *(added in Phase 0F)* performs **iterative error-driven delta-rule learning** with bounded learning rate $\eta \in (0, 2]$:
    $$M_{\text{slot}} \leftarrow M_{\text{slot}} + \eta \cdot \frac{(\text{target} - M_{\text{slot}} k)\, k^\top}{\|k\|_2^2}$$
    Minimizes $\frac{1}{2}\|\text{target} - M_{\text{slot}} k\|_2^2$ gradually across updates without one-shot overwrite.

### 2.2 `NativeMLP` (`stdlib/nn_native.ydv`, used by `stdlib/qnmf_cognition.ydv`)
- **Trainable Parameters:** `w1` $(d_{\text{in}}, d_{\text{hid}})$, `b1` $(d_{\text{hid}})$, `w2` $(d_{\text{hid}}, d_{\text{out}})$, `b2` $(d_{\text{out}})$, updated via `mlp_train_step` (exact MSE backprop + SGD).
- `nn_adaptive_infer(m, x, tau_low)` is **inference-only** over `NativeMLP` with confidence-gated early abstention.

---

## 3. Parameter Shapes & Computational Complexity

| Procedure | Module | Input / State Shapes | Time Complexity | Space Complexity |
| :--- | :--- | :--- | :--- | :--- |
| `qnmf_v4_new(d, s)` | `qnmf_v4.ydv` | `mats`: $(s \cdot d^2)$, `slot_load`: $(s)$ | $O(s \cdot d^2)$ (OS zero-init) | $O(s \cdot d^2 + s)$ |
| `qnmf_v4_select_slot(f)` | `qnmf_v4.ydv` | `slot_load`: $(s)$ | $O(s)$ | $O(1)$ |
| `qnmf_v4_store(f, slot, k, v)` | `qnmf_v4.ydv` | $k, v \in \mathbb{R}^d$, $M_{\text{slot}} \in \mathbb{R}^{d \times d}$ | $O(d^2)$ | $O(1)$ |
| `qnmf_v4_delta_update(f, slot, k, target, lr)` | `qnmf_v4.ydv` | $k, \text{target} \in \mathbb{R}^d$, $M_{\text{slot}} \in \mathbb{R}^{d \times d}$ | $O(d^2)$ | $O(1)$ |
| `qnmf_v4_recall_slot(f, slot, q, out)` | `qnmf_v4.ydv` | $q, \text{out} \in \mathbb{R}^d$, $M_{\text{slot}} \in \mathbb{R}^{d \times d}$ | $O(d^2)$ | $O(1)$ |
| `qnmf_v4_cosine(a, b, d)` | `qnmf_v4.ydv` | $a, b \in \mathbb{R}^d$ | $O(d)$ | $O(1)$ |
| `qnmf_v4_query_best(f, q, protos, n_p, ...)` | `qnmf_v4.ydv` | `protos`: $(n_p \cdot d)$ | $O(s \cdot (d^2 + n_p \cdot d))$ | $O(d)$ |
| `nn_adaptive_infer(m, x, tau_low)` | `qnmf_cognition.ydv` | $x \in \mathbb{R}^{d_{\text{in}}}$, `w1`: $(d_{\text{in}} \cdot d_{\text{hid}})$, `w2`: $(d_{\text{hid}} \cdot d_{\text{out}})$ | $O(d_{\text{in}} \cdot d_{\text{hid}} + d_{\text{hid}})$ | $O(d_{\text{hid}})$ |
| `qnmf_multiscale_recall(f, keys_flat, q, out_v)` | `qnmf_cognition.ydv` | `keys_flat`: $(s \cdot d)$, $q, \text{out}_v \in \mathbb{R}^d$ | $O(s \cdot d + d^2)$ | $O(1)$ |
| `skill_compose_macro(f, a, b, k, dst)` | `qnmf_cognition.ydv` | 2 recalls + 1 store on $(d \times d)$ slots | $O(d^2)$ | $O(d)$ |

---

## 4. Defects Identified & Fixed (Phase 0F)

### 4.1 `stdlib/qnmf_v4.ydv`
1. **Allocation & `qnmf_v4_new` Guards:** Added `n < 0` clamping and `VirtualAlloc` null checks (`hdr == 0`, `data == 0` with `VirtualFree` cleanup) in `_q4_alloc_f64_arr` / `_q4_alloc_i64_arr`. Added `d <= 0 || s <= 0` and `int64` multiplication overflow / `134217728`-element cap guards in `qnmf_v4_new` (returning a safe `dim=0, num_slots=0` empty fabric).
2. **`qnmf_v4_select_slot` & `qnmf_v4_recall_slot` Bounds:** Added `f.num_slots <= 0 || f.dim <= 0` guards (preventing `sl[0]` out-of-bounds read on empty fabric).
3. **`qnmf_v4_store` NaN & Zero-Norm Guards:** Added `d <= 0 || f.num_slots <= 0` check and IEEE-754 `NaN` checks (`knorm2 != knorm2 || vsum != vsum`) so `NaN` inputs cannot bypass `knorm2 <= 0.000001` and corrupt `M_slot`.
4. **`qnmf_v4_delta_update` Added:** Implemented normalized error-driven delta-rule update with slot bounds (`-1`), zero-norm/NaN key/target checks (`-2`), and learning rate bounds `0.0 < lr <= 2.0` (`-3`).
5. **`qnmf_v4_cosine` Numerical Range & NaN Fix:** Replaced fixed `g = max(prod, 1.0)` initial guess (which failed to converge in 12 Newton steps for small vectors like `1e-5` where `prod = 1e-10`) with range-reduced Newton-Raphson (`prod` scaled into `[0.25, 1.0)`), lowered zero-norm threshold to `na <= 1e-12 || nb <= 1e-12`, added `NaN` guards, and clamped output to `[-1.0, 1.0]`.
6. **`qnmf_v4_query_best` Empty-Fabric & Bounds Guards:** Added `d <= 0 || num_slots <= 0 || n_protos <= 0`, `NaN` threshold checks, and explicit `any_active == 0` abstention (`-1`).

### 4.2 `stdlib/qnmf_cognition.ydv`
1. **`nn_adaptive_infer`:** Added `m.in_dim <= 0 || m.hid_dim <= 0 || m.out_dim <= 0 || tau_low != tau_low` guard, `NaN` abstention (`s != s` and `out != out` yield `-1`), and proper `w2[j * m.out_dim]` striding.
2. **`qnmf_multiscale_recall`:** Added `f.dim <= 0 || f.num_slots <= 0` guard before `half_d` clamping and `q[ci]` indexing.
3. **`skill_compose_macro`:** Added `f.dim <= 0 || f.num_slots <= 0` guard and checked `qnmf_v4_store` return code (returning `-3` on store failure instead of silently returning `2`).
