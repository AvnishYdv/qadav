# M110 Regression Report

- **Bootstrap (`scripts/bootstrap.ps1`):** `PASS` (`Stage1==Stage2==Stage3`, `1475E40309AEC71CF7F85F5B9A3215983E90FAD8DD9CF84E8AA270E36534801C`).
- **M110 New Suite (`scripts/test_m110_dll_gc_ckpt_avx2.ps1`):** `5/5 PASS`.
- **Preserved M109 & Earlier Suites (`28/28` PASS):**
  - `test_m109_selfhost_gc_qnmf.ps1` (`5/5` PASS)
  - `test_m108_advancements.ps1` (`3/3` PASS)
  - `test_m107_completion.ps1` (`4/4` PASS)
  - `test_m106_low_cost_ai.ps1` (`5/5` PASS)
  - `test_m105_innovations.ps1` (`5/5` PASS)
  - `test_m104_ai_native_and_qnmf.ps1` (`5/5` PASS)
  - `test_m103_ecosystem.ps1` .. `test_m88_completion.ps1`, `test_p17_ecosystem.ps1`, `verify_qnmf_finite_difference.ps1`, `test_p13_qnmf_dynamic_slots.ps1`, `test_p14_qnmf_advanced.ps1`, `test_p14_quantum_native.ps1` — all `PASS`.
  - Note: `scripts/test_m96_unified_compiler.ps1` TEST 2 was updated from `export process` (now supported by Unified IR in M110) to `declare i64 @unknown_ext_fn_m96()` so the `code=24` no-silent-fallback gate continues to be tested (`6/6 PASS`).
- **Total:** `29/29` suites PASS (`0` failures).
