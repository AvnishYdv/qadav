# QNMF vs Transformer — Reproduction Guide (M116 Phase 0H)

## 1. Environment
- **OS / Hardware:** Windows 10/11 x64, `Intel(R) Core(TM) i5-6200U CPU @ 2.30GHz` (CPU-only)
- **Compiler:** `bin/qyn_native.exe` (`SHA256=99F36A5A1189822ECBFDA6F3320FC35CBB85886D1BE9C073D1FD43D67F00BE36`)
- **Zero External AI Dependencies:** Pure Qadav `.ydv` compiled with `--ir-backend`.

## 2. Exact Reproduction Commands

```powershell
# 1. Verify self-hosting compiler (optional if bin/qyn_native.exe is already built)
powershell -ExecutionPolicy Bypass -File scripts/bootstrap.ps1

# 2. Verify finite-difference gradients (<1e-9) and Q8 fast parity
powershell -ExecutionPolicy Bypass -File scripts/test_m116_phase0h_math.ps1

# 3. Verify zero regressions on Phase 0F QNMF & AI suite
powershell -ExecutionPolicy Bypass -File scripts/test_m116_phase0f.ps1

# 4. Run Phase 0H multi-scale (N=16..256) & 5-seed QNMF vs Transformer benchmark
powershell -ExecutionPolicy Bypass -File scripts/bench_m116_phase0h.ps1
```

## 3. Expected Verified Outputs
- `test_m116_phase0h_math.ps1`: `MLP_CE_FD_W1_E9=0`, `MLP_CE_FD_B2_E9=0`, `TF_FD_WQ_E9=0`, `TF_FD_WK_E9=0`, `TF_FD_WV_E9=0`, `TF_FD_WOUT_E9=0`, `TF_FD_EMB_E9=0`, `Q8_FAST_DIFF_E9=538439`.
- `test_m116_phase0f.ps1`: `EXIT 0`, `HONEST SCIENTIFIC VERDICT: MIXED`.
- `bench_m116_phase0h.ps1`:
  - `N=256, D=32`: `QNMF-0H` `253/256` (`98.8%`) in `140 ms` vs `QNMF-Orig` `179/256` (`69.9%`) in `5297 ms`; sequence batch `156 ms` vs `1641 ms` (`10.52×` vs `NativeTransformer`).
  - 5-seed `N=64` noisy retrieval: `98.1%` vs `85.0%` (`QNMF-Orig`).
  - 5-seed 2-hop / 3-hop: `100.0% / 100.0%` vs `85.0% / 77.5%` (`QNMF-Orig`).
  - 5-seed LM (`seq=16, vocab=8`): `NativeTransformer` `58.8%` vs `NativeMLP-CE` `50.0%`.


## 4. M117 `QNMF-v5` Reproduction

```powershell
powershell -ExecutionPolicy Bypass -File scripts/bench_m117_qnmf_v5.ps1
```
