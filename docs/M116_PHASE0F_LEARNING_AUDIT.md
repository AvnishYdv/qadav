# M116 Phase 0F — Learning, Autograd & Optimization Audit

**Owner:** Agent B (Learning & Optimization Lead)  
**Scope:** `stdlib/nn_native.ydv`, `stdlib/quantum_ai.ydv`, and benchmark/autograd verification scripts (`scripts/verify_qnmf_finite_difference.ps1`, `scripts/test_autograd_multiepsilon.ps1`, `scripts/benchmark_qnmf_fair_controlled.ps1`, `scripts/benchmark_qnmf_vs_transformer.ps1`).

---

## 1. Benchmark & Autograd Script Investigation (`$qWeight` vs Nominal Parameter Parity)

### 1.1 `scripts/benchmark_qnmf_fair_controlled.ps1`
- **Nominal Claim (Lines 38–53):** Claims exact parameter-count normalization of `12 * D^2 = 49,152` trainable FP32 parameters per layer (`L = 2`, `98,304` total parameters) for both QNMF and Transformer.
- **Actual Execution (Lines 95–156):**
  - Part 2 (`[62..90]`) computes memory footprint tables purely from closed-form analytical formulas (`$transAttnBytes`, `$qnmfStateBytes`, etc.) without instantiating any QNMF or Transformer tensors.
  - Part 3 (`[118..136]`) trains a **1-parameter scalar linear model in PowerShell**:
    ```powershell
    $qWeight = 0.1
    $pred = $qWeight * $input
    $diff = $pred - $target
    $grad = [Math]::Max(-5.0, [Math]::Min(5.0, (2.0 * $diff * $input) / 100.0))
    $qWeight -= $lr * $grad
    ```
  - No 98,304-parameter model is ever constructed or trained, no Transformer baseline is run in Part 3, and no `.ydv` / `qyn_native.exe` runtime is invoked.
  - **Loss Scaling Bug:** Inside the 100-sample training loop, `$epLoss += ($diff * $diff) / 100.0`, and at epoch end `$qLoss0 = $epLoss / 100.0` (dividing by `10,000` instead of `100`). Similarly, `$qTestLoss` divides by `25` twice (`625` instead of `25`).

### 1.2 `scripts/benchmark_qnmf_vs_transformer.ps1`
- **Actual Execution (Lines 79–147):** Both `$qnmfWeight` and `$transWeight` are identical **1-scalar** PowerShell linear regression loops (`$pred = $weight * $input`, `init = 0.1`, `lr = 0.001`, gradient clipped to `[-5.0, 5.0]`), producing identical training/test losses. Neither executes QNMF recurrence nor Transformer attention, and the same double-division loss bug (`/ 10000`, `/ 625`) is present.

### 1.3 `scripts/verify_qnmf_finite_difference.ps1` & `scripts/test_autograd_multiepsilon.ps1`
- Both scripts are **pure PowerShell** simulations; neither compiles or runs `.ydv` code (`nn_native.ydv` or `quantum_ai.ydv`) via `qyn_native.exe`.
- In `test_autograd_multiepsilon.ps1` (Lines 59–60 vs 88–94), comments claim a **Swish** nonlinear readout (`Z * Sigmoid(Z)`) and long-sequence recurrent gradient flow, but `Compute-Loss` and `Compute-Analytical-Grads` actually compute a purely linear readout `z_j = H_t * W + B` (and `S_t` has no trainable parameters). Part 3 only checks `||m|| > 0 && ||v|| > 0` after 1 step without applying an Adam parameter update.

---

## 2. `stdlib/nn_native.ydv` (`NativeMLP`) Audit & Fixes

### 2.1 Architecture & Trainable Parameter Count
For `mlp_new(in_d, hid_d, out_d, seed)`:
- `w1`: `in_d * hid_d` (`float64`, row-major `[i * hid_d + j]`)
- `b1`: `hid_d` (`float64`, zero-initialized)
- `w2`: `hid_d * out_d` (`float64`, row-major `[j * out_d + k]`)
- `b2`: `out_d` (`float64`, zero-initialized)
- Total trainable parameters: `(in_d * hid_d) + hid_d + (hid_d * out_d) + out_d`.

### 2.2 Forward & Backpropagation Audit
- `mlp_forward`: Computes `h_act[j] = ReLU(b1[j] + sum_i x[i] * w1[i, j])` and `y_pred[k] = b2[k] + sum_j h_act[j] * w2[j, k]`. Exact.
- `mlp_train_step`:
  - Loss: $L = \frac{1}{2} \sum_{k=0}^{\text{out\_dim}-1} (\hat{y}_k - y_k)^2$.
  - `dy[k] = y_pred[k] - target[k]` ($\partial L / \partial \hat{y}_k$). Exact.
  - `dh[j] = (h_act[j] > 0 ? sum_k dy[k] * w2[j, k] : 0)` computed **before** `w2` is updated. Exact.
  - SGD updates: `b2[k] -= lr * dy[k]`, `w2[j,k] -= lr * dy[k] * h_act[j]`, `b1[j] -= lr * dh[j]`, `w1[i,j] -= lr * dh[j] * x[i]`. Exact.

### 2.3 Bugs Fixed in `stdlib/nn_native.ydv`
1. **Missing Bounds Validation:**
   - `_nn_alloc_f64_arr(n)` now clamps negative lengths and allocates at least 1 element so `VirtualAlloc` never receives a non-positive size.
   - `mlp_new(in_d, hid_d, out_d, seed)` now validates `in_d, hid_d, out_d` in `(0, 65536]`, returning a zero-dim sentinel `NativeMLP` (`in_dim = 0, hid_dim = 0, out_dim = 0`) on invalid dims.
   - `mlp_forward(m, x)` now returns `-1` if `m.in_dim <= 0 || m.hid_dim <= 0 || m.out_dim <= 0`.
   - `mlp_train_step(m, x, target, lr)` now returns `-1.0` if `m.in_dim <= 0 || m.hid_dim <= 0 || m.out_dim <= 0 || lr <= 0.0` (preventing negative-`lr` gradient ascent or invalid-dim memory access).
2. **Per-Step `VirtualAlloc` Leak in `mlp_train_step`:**
   - `mlp_train_step` previously leaked `dy` and `dh` headers/data buffers on every call. Both `dy` and `dh` are now freed via `VirtualFree` before returning `loss`.
3. **Checkpoint APIs Preserved:** `mlp_save_checkpoint` and `mlp_load_checkpoint` remain unchanged and verified.

---

## 3. `stdlib/quantum_ai.ydv` Audit & Fixes

1. **`qi_rank1_compress` Scale Bug Fixed:**
   - Previously, `sq = unorm2` with 8 Newton-Raphson steps failed to converge when `unorm2` was large (e.g., `[[1000, 2000], [3000, 6000]]` produced `unorm2 ~ 2.5e15` on iter 1, yielding `MSE = 3,657,981.71` even with 24 steps).
   - Fixed by pre-scaling `u_out` by `max_u = max_r |u_out[r]|` before computing `unorm2` (keeping `unorm2` in `[1.0, m]`) and running 16 Newton-Raphson steps with threshold `1e-18`. Verified `MSE = 2.75e-25`.
2. **Bounds Validation Added Across All Functions:**
   - `_qi_alloc_f64_arr(n)`: guards `n <= 0`.
   - `qi_rank1_compress`: returns `-1` if `w.rows <= 0 || w.cols <= 0 || iters <= 0`.
   - `qi_rank1_mse`: returns `-1.0` if `w.rows <= 0 || w.cols <= 0` (prevents division by zero).
   - `tn_plan_chain_3`: returns `-1` if any dimension `<= 0`.
   - `tn_exec_chain_3_planned`: returns `-1` on non-positive or mismatched matrix dimensions.
   - `hcq_boundary_check`: returns `-1` if `n_qubits <= 0 || non_clifford_gates < 0`.
   - `prob_linear_propagate`: returns `-1` if `n <= 0` or any `var_x[i] < 0.0`.

---

## 4. Real `.ydv` Verification Results (`qyn_native.exe ... -I stdlib --ir-backend`)

### 4.1 `NativeMLP(3, 4, 2)` Finite-Difference Check ($\varepsilon = 10^{-5}$, `lr = 0.01`)
All 4 parameter groups compared `(theta_old - theta_new) / lr` against central difference `(L(theta+eps) - L(theta-eps)) / (2*eps)`:

| Parameter Group | Params | $\sum \|\text{grad}_{\text{num}}\|$ | Max Abs Error | Status |
|---|---:|---:|---:|---|
| `w1` | 12 | `0.15929709066987` | `4.8017e-13` | PASS |
| `b1` | 4 | `0.06637378777950` | `2.2621e-13` | PASS (incl. `b1[1]=0` ReLU=0 branch) |
| `w2` | 8 | `1.20325102537580` | `4.3576e-13` | PASS |
| `b2` | 2 | `0.27554713247328` | `2.3728e-13` | PASS |

### 4.2 Convergence, Checkpoint & Bounds
- **XOR `NativeMLP(2, 6, 1)` (600 epochs, `lr = 0.1`):** Initial total loss `1.266240` -> Final loss `4.6619e-21`.
- **Checkpoint Roundtrip (`mlp_save_checkpoint` / `mlp_load_checkpoint`):** Loaded model total loss `1.8475e-12`.
- **Bounds Checks:** `mlp_new(0, 4, 1, 42)`, `mlp_forward` on invalid model, `mlp_train_step` with `lr = 0.0` / `-0.05`, `tn_plan_chain_3(0,...)`, `hcq_boundary_check(4, -1)`, and `prob_linear_propagate` with `n=0` / negative variance all returned `-1` / `-1.0`.
- **`qi_rank1_compress` on `[[1000, 2000], [3000, 6000]]` (5 iters):** `qi_rank1_mse = 2.7465e-25`.
