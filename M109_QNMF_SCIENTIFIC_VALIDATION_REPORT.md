# M109 QNMF Scientific Validation Report

- **Scope (`stdlib/qnmf_lowcost.ydv` + `scripts/test_m109_selfhost_gc_qnmf.ps1`):**
  - Evaluated `QnmfV4Fabric` -> `QnmfCompactQ8` across 5 seeds (`D=32`, `S=12`, 8 bound tasks split into Task A `0..3` and Task B `4..7` added sequentially).
- **Measured Results:**
  - Clean exact recall: `40/40` (`100%`)
  - Noisy OOD recall (`0.25` perturbation on unrelated dimension): `40/40` (`100%`)
  - Continual Task A retention after Task B addition: `20/20` (`100%`)
  - Unchained adversarial query (unbound dimensions `24..31`): `0/5` false positives (`max < 0.01`)
  - M108 `D=64` 5-seed (`80/80`) and M106 `D=16` (`20/20`) suites also re-verified `PASS`.
- **Honest Scope:** These benchmarks validate associative key-value capacity, INT8 quantization fidelity, and continual slot non-interference on structured sparse/orthogonal representations; they do not establish general natural-language AGI.
