# M110 QNMF Scientific Validation Report

- **Preserved & Re-Verified Suites (`29/29` run):**
  - `M109-F`: 5-seed `D=32, S=12` -> Clean `40/40`, Noisy `40/40`, Continual `RetA=20/20`, Unchained FP `0/5`.
  - `M108-H/J`: 5-seed `D=64, S=16` -> `80/80` + persistent checkpoint `16/16` (`65,696 B`).
  - `M106`: `LowCostQ8MLP` 5-seed `25/25` (`6.29x` checkpoint reduction) + `QnmfCompactQ8` `20/20` (`8.00x` slot RAM reduction).
  - `verify_qnmf_finite_difference.ps1`: Double-sided finite-difference gradient check (`|delta| < 1e-5`) + fair baseline scaling (`N=2048`: Transformer `2096 MB` vs QNMF `32.5 MB`, `64.49x`, strict `O(N)` memory).
- **Honest Scientific Boundary:** Results validate associative key-value recall, INT8 quantization, and `O(N)` streaming state updates; they do not establish general natural-language understanding or universal Transformer replacement.
