# Native Independence Closure — Phase 0 Baseline Audit

**Date:** 2026-12-05  
**Repository:** `AvnishYdv/qadav`  
**HEAD Commit:** `7a29a1cc0d3c3177b77660c484c43c713b262a36` (`main`)  
**Working Tree:** Clean (`git status -s` empty), single worktree `C:/Users/avnis/Downloads/Qadav`.

## 1. Compiler, Runtime & Bootstrap Baseline

- **Self-Hosted Compiler Source:** `compiler/qyn_native.ydv` + `compiler/qyn_ir.ydv` + `compiler/qyn_regalloc.ydv` + `compiler/qyn_linker.ydv` + `compiler/qyn_incremental.ydv` (pure `.ydv`).
- **Active Compiler Binary:** `bin/qyn_native.exe` (`SHA256=012384975A4ABE076480F6AB3E0F70257EC57C652ADBA2ECCE884EA10CF91743`, `1,199,616` bytes, `[IR-BACKEND] fns=252`).
- **Stage 0 Seed Binary:** `bootstrap/stage0/qyn_stage0_seed.exe` (`SHA256=99F36A5A1189822ECBFDA6F3320FC35CBB85886D1BE9C073D1FD43D67F00BE36`, `1,155,584` bytes) — **checked-in precompiled PE32+ seed**.
- **Current Bootstrap Mechanism:** `scripts/bootstrap.ps1` (invokes **PowerShell** to verify Stage 0 hash and run Stage 0 -> Stage 1 -> Stage 2 -> Stage 3).
- **Current Native Test Suite:** `tests/qadav_native_suite.ydv` -> `bin/qadav_test_suite.exe` (pure `.ydv`, passes with `rc=0`, `[IR-BACKEND] fns=120`).

## 2. Broken / Non-Native Infrastructure Found at Baseline

1. **`.github/workflows/ci.yml`:** Broken — uses `shell: pwsh`, calls `powershell -ExecutionPolicy Bypass -File scripts/bootstrap.ps1` and **25+ deleted `.ps1` scripts** (starting with `scripts/test_m116_phase0a.ps1`).
2. **`Makefile`:** Broken — sets `SHELL = powershell.exe`, references `LEGACY_BINARY = bin/qyn.exe`, `legacy-go-*` targets, and **23 deleted `.ps1` scripts**.
3. **`install_qadav.bat`:** Broken — invokes `powershell` on deleted `scripts/install_qadav.ps1`.
4. **Legacy Unused Files Still Tracked:**
   - `compiler/qyn_native.ps1`, `compiler/*.psm1` (4 PowerShell compiler modules).
   - `scripts/install-llvm.sh`, `scripts/bootstrap.sh`.
   - `internal/runtime/*.h` (45 legacy C headers).
   - `tmp_m105_tests/*.obj`, `tmp_m106_tests/*.obj`, `tmp_m107_tests/*.obj`, `tmp_m108_tests/*.obj` (17 tracked `.obj` artifacts).
   - `.golangci.yml` (unused Go linter config).
   - `projects/industrial_diagnostics_agent/.../*.ps1` (2 `.ps1` helper scripts).
