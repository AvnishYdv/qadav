# Native Independent Verification Report

**Date:** 2026-12-05  
**Environment:** Single Windows x64 host (`C:/Users/avnis/Downloads/Qadav`)

## 1. Verification Procedure Executed

1. Verified `git grep -n -E "powershell|pwsh|\.ps1" -- .github/ Makefile install_qadav.bat tools/ tests/ compiler/ stdlib/` returned **0 matches**.
2. Executed full build & verification via `cmd.exe` (no PowerShell, no Clang/LLVM/LLD, no Python/Go/Rust/C):
   ```cmd
   cmd /c "bootstrap\stage0\qyn_stage0_seed.exe tools\qadav_boot.ydv -I internal\qadav_native --ir-backend -o bin\qadav_boot.exe && bin\qadav_boot.exe && bin\qyn_native.exe tests\qadav_ci_runner.ydv --ir-backend -o bin\qadav_ci_runner.exe && bin\qadav_ci_runner.exe"
   ```
3. Verified `Stage1 == Stage2 == Stage3` (`1,199,616` bytes, `[IR-BACKEND] fns=252`, `sha3_ct_compare == 0`) and `CI-01`..`CI-06` all passed (`rc=0`).

## 2. Environment Limitation (Honest Disclosure)

- Executed on a **single Windows x64 development machine**; a second independent physical machine and live GitHub Actions runner execution after push were not independently observed in this local session. Therefore, GitHub Actions CI is **NOT VERIFIED** until triggered on GitHub, and Linux/macOS/QPU gates remain **BLOCKED**.
