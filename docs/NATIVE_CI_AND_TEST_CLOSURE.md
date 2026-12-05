# Native CI & Test Closure Report

**Date:** 2026-12-05  
**CI Workflow:** [.github/workflows/ci.yml](file:///c:/Users/avnis/Downloads/Qadav/.github/workflows/ci.yml)  
**CI Runner:** [tests/qadav_ci_runner.ydv](file:///c:/Users/avnis/Downloads/Qadav/tests/qadav_ci_runner.ydv)

## 1. Stale Failure Reproduced & Fixed

- **Baseline Failure:** `.github/workflows/ci.yml` previously used `shell: pwsh`, `powershell -ExecutionPolicy Bypass -File scripts/bootstrap.ps1`, and 25+ deleted `.ps1` scripts (starting with `scripts/test_m116_phase0a.ps1`). `Makefile` and `install_qadav.bat` likewise invoked deleted `.ps1` scripts.
- **Closure:**
  - Replaced `.github/workflows/ci.yml` with `shell: cmd` invoking `bootstrap/stage0/qyn_stage0_seed.exe`, `tools/qadav_boot.ydv`, and `tests/qadav_ci_runner.ydv`.
  - Updated `Makefile` (`SHELL = cmd.exe`) and `install_qadav.bat` (pure `cmd` + `qadav_boot.exe` + 4 developer tools).
  - Deleted `scripts/bootstrap.ps1`, `scripts/bootstrap.sh`, `scripts/install-llvm.sh`, `compiler/*.ps1`, `compiler/*.psm1`, and `projects/**/*.ps1`.
  - Verified `git grep -E "powershell|pwsh|\.ps1" -- .github/ Makefile install_qadav.bat tools/ tests/ compiler/ stdlib/` returns **0 matches**.
