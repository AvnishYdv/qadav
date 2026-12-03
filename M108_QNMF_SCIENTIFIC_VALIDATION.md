# M108 QNMF Scientific Validation

**Date:** 2026-12-03

- **D=64, S=16 Multi-Seed Continual Evaluation (`test_m108_advancements.ps1` TEST 3):**
  - 5 seeds (`42, 123, 999, 2026, 7777`) x 16 tasks = **`80/80` (`100%`, `StdDev=0.0`)** using `QnmfCompactQ8` (`1 byte/entry` INT8 slot matrices).
- **Persistent Associative Memory (`qnmf_q8_save_persistent` / `qnmf_q8_load_persistent`):**
  - Serializes `65,696 B` with FNV-1a checksum and restores `16/16` exact recalls after disk reload.
- **Fairness Note:** Preserves M107's capacity boundary (`S` orthogonal slots) and makes no unsupported superiority claim over large pretrained Transformers on open-ended NLP.
