# M107 Regression Report

**Date:** 2026-12-03

- **Scope:** All 26 native & QNMF regression suites (`test_m107_completion.ps1` through `test_m88_completion.ps1`, `test_p17_ecosystem.ps1`, and 4 QNMF scientific suites).
- **Result:** `TOTAL=26/26 FAILED_SUITES=0` — zero regressions introduced in M1–M106 functionality.
- **Preserved:** All M104, M105, and M106 APIs (`ie_save_q8_ckpt`, `ie_grad_accum_step`, `QnmfCompactQ8`, `QNeutralCircuit`, `m106_worker`/`m106_coord`) remain intact alongside the new M107 APIs (`automem.ydv`, `ie_save_q8_full_ckpt`, `ie_load_q8_full_ckpt`, `GradAccumState`, `avx2_ai.ydv`).
