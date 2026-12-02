# M96-C1 Baseline and Changelog

**Milestone:** M96-C1 — Clean-Clone Bootstrap, Seed Independence & Full CI Verification  
**Date:** 2026-12-02  
**Environment:** Windows 10/11 x64 (`Intel Core i5-6200U`, 8 GB RAM) + GitHub Actions (`windows-latest`)  
**Baseline Commit:** `bc7d8b621cf11bd6f01d26cf3a8d1dd0a5866564`  
**Implementation Commit:** `def6805bea9b004396a077713fc5affe62d1dbcd`  

## 1. Root Cause of CI Failure (`46855879614`)
- `.gitignore` excluded `/bin/`, `bin/`, and `*.exe`. As a result, `bin/qyn_native.exe` was never tracked in Git (`git ls-files bin/` was empty).
- On a clean checkout, `.github/workflows/ci.yml` checked `if (-not (Test-Path 'bin/qyn_native.exe'))` and exited `1`, skipping all bootstrap and regression steps.
- Probed `compiler/qyn_native.ps1` (`qadav_backend_engine.psm1`) in a clean detached worktree: it failed with `rc=2` on both `compiler/qyn_stage1_boot.ydv` (Unicode syntax `⦅ ⸴ ⦆ ·`) and `compiler/qyn_native.ydv` (module `qyn_regalloc` / `qyn_linker`), proving no source-level Stage 0 compiler existed in the repo after Go `cmd/qyn` retirement.

## 2. Files Changed & Why
- `bootstrap/stage0/qyn_stage0_seed.exe` (added, `530,944 B`): Verified Stage 0 seed binary required to break the self-hosting circularity on clean checkouts.
- `bootstrap/stage0/SEED_SHA256.txt` (added): Cryptographic manifest (`SHA256=3E66AB39C91A89941216BD5D310C0728246E36530780D1F4ACCFAFB87D5EB515`, `SIZE=530944`, `COMMIT=bc7d8b621cf11bd6f01d26cf3a8d1dd0a5866564`).
- `.gitignore` (updated): Kept `/bin/`, `bin/`, and `*.exe` ignored for build outputs while un-ignoring `!bootstrap/stage0/qyn_stage0_seed.exe`.
- `scripts/bootstrap.ps1` (added): Verifies Stage 0 PE magic, size, and SHA-256 against `SEED_SHA256.txt`, runs isolated Stage 0 -> Stage 1 -> Stage 2 -> Stage 3 bootstrap, enforces `Stage2 == Stage3` fixed point, and atomically installs `bin/qyn_native.exe`.
- `Makefile` (updated): `build` and `bootstrap` targets delegate to `scripts/bootstrap.ps1`.
- `.github/workflows/ci.yml` (updated): Replaced missing-`bin/qyn_native.exe` check with `scripts/bootstrap.ps1` and added QNMF verification step.

**Status:** **PASS**  
**Independent Verification:** Verified via clean clone (`def6805`) and GitHub Actions run `46862016854`.
