# M115 — Qadav v1.0 Release Audit

## 1. Release Readiness Verdict
- **Windows x64 Native Toolchain & Language (Qadav v1.0):** **VERIFIED** (`30/30` regression suites passing, deterministic 3-stage Unified IR self-hosting fixed point, all 4 developer tools built via `--ir-backend`).
- **8-Category Ecosystem Score:** **99.18%** (+0.60% over M110 `98.58%`).
- **Score A (21-Category Language Audit):** **98.10%** (+1.35% over M110 `96.75%`); Strict 24-Criterion Gate: **22.5/24 (93.75%)**.
- **Score B (7-Category Research Ecosystem):** **97.00%** (preserved; research track continues in `M116+`).

## 2. Reproducible 3-Stage Self-Hosting Bootstrap
- Source: `compiler/qyn_native.ydv`
- Backend: `[IR-BACKEND] fns=242`
- Stage 1 == Stage 2 == Stage 3 SHA-256: `5A111B2E014F13214E716C1D84BDEA7C3D00C6B8949EE370EC4C1B1030B189DA` (`1,001,984` bytes)
- Installed to `bin/qyn_native.exe` and `bootstrap/stage0/qyn_stage0_seed.exe` (with matching `bootstrap/stage0/SEED_SHA256.txt`).

## 3. Regression & CI Status
- **30/30 Suites Passing:** `test_m115_v1_release_audit.ps1` (`4/4`) + all 29 M88–M110 & QNMF suites (`test_m110` down to `test_m88`, `test_p17`, and 4 QNMF suites).
- CI workflow `.github/workflows/ci.yml` and `Makefile` (`test-m115`) updated to run `scripts/test_m115_v1_release_audit.ps1`.

## 4. Honest Platform & Hardware Boundaries (Not Claimed as 100%)
- **Linux ELF64 execution:** `BLOCKED` on this Windows host (`WSL_RC=50`; ELF64 header/emitter verified structurally in `M103`).
- **macOS Mach-O 64 execution:** `BLOCKED` (no macOS hardware available).
- **Physical multi-machine distributed execution:** `BLOCKED` (loopback multi-process WinSock2 verified in `M106`; no second physical host).
- **Real QPU hardware:** `BLOCKED` (classical/hardware-neutral simulation only).
