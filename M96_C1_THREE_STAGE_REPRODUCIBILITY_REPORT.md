# M96-C1 Three-Stage Reproducibility Report

**Tested Commit:** `def6805bea9b004396a077713fc5affe62d1dbcd`  
**Date & Environment:** 2026-12-02, Windows x64 (`Qadav_clean_clone` & GitHub Actions `windows-latest`)  

## 1. Stage-by-Stage Hash Comparison
| Stage | Compiler Used | Output Binary | Size (B) | SHA-256 |
|---|---|---|---:|---|
| Stage 0 | Tracked Seed (`SEED_SHA256.txt`) | `bootstrap/stage0/qyn_stage0_seed.exe` | 530,944 | `3E66AB39C91A89941216BD5D310C0728246E36530780D1F4ACCFAFB87D5EB515` |
| Stage 1 | Stage 0 | `tmp_bootstrap/stage1.exe` | 530,944 | `3E66AB39C91A89941216BD5D310C0728246E36530780D1F4ACCFAFB87D5EB515` |
| Stage 2 | Stage 1 | `tmp_bootstrap/stage2.exe` | 530,944 | `3E66AB39C91A89941216BD5D310C0728246E36530780D1F4ACCFAFB87D5EB515` |
| Stage 3 | Stage 2 | `tmp_bootstrap/stage3.exe` -> `bin/qyn_native.exe` | 530,944 | `3E66AB39C91A89941216BD5D310C0728246E36530780D1F4ACCFAFB87D5EB515` |

- `Stage2 == Stage3`: **`True`**
- `Stage1 == Stage2 == Stage3`: **`True`**

## 2. What Identical Hashes Prove vs. Do Not Prove
- **Proved:** Given `qyn_stage0_seed.exe` and `compiler/qyn_native.ydv`, compilation is deterministic (no timestamps, uninitialized memory, or ASLR/non-deterministic layout leaks in the PE32+ output) and has reached a fixed point (`Stage2 == Stage3`).
- **Not Proved:** Identical hashes alone do **not** prove the absence of a Ken Thompson "Trusting Trust" backdoor in Stage 0, nor do they prove source-level compilation without any Stage 0 binary.

**Status:** **PASS**
