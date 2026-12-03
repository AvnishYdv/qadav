# M109 AI Capability and Baseline Benchmark

- **QNMF-Q8 vs FP64 Transformer Memory Scaling (re-verified in `scripts/verify_qnmf_finite_difference.ps1`):**
  - `N=64`: Transformer `3.5 MB` vs QNMF `1.5 MB` (`2.33x`)
  - `N=512`: Transformer `140 MB` vs QNMF `8.5 MB` (`16.47x`)
  - `N=2048`: Transformer `2096 MB` vs QNMF `32.5 MB` (`64.49x`, strict `O(N)` scaling)
- **QNMF-v4 & Q8 Multi-Seed Accuracy & Retention:**
  - `M109-F` (`D=32, S=12`, 5 seeds): Clean `40/40`, Noisy `40/40`, Continual `RetA=20/20`, Unchained FP `0/5`.
  - `M108` (`D=64`, 5 seeds): `80/80` + persistent checkpoint `16/16` roundtrip.
  - `M106` (`LowCostQ8MLP`, 5 seeds): `25/25`, `6.29x` checkpoint reduction (`176 B -> 28 B`).
- **Honest Boundary:** QNMF excels at streaming linear associative state and continual slot retention; it does not universally replace full bidirectional cross-attention.
