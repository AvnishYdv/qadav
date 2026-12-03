# M100 Complete Regression Evidence

**Verified Compiler (`bin/qyn_native.exe`):** `SHA256 = 6AF08D5B9A43F20CE31AB2C3BE3F47A070D2FE72A2FC59A6F75C905C18D1CC0B` (`1,055,232` bytes)  
**Bootstrap (`scripts/bootstrap.ps1`):** `Stage1 == Stage2 == Stage3` (`655.55 ms / 841.79 ms / 1044.38 ms`)  
**Full Regression Log:** `task-75240` (**`TOTAL_SUITES=19 FAILED_SUITES=0`**, all `RC=0`)

| # | Suite | Exit | Result Summary |
|---:|---|---:|---|
| 1 | `scripts/test_m100_unified_completion.ps1` | 0 | `passed=6 failed=0` (Generics, bounds, Float64/XMM, Tensor2D, Win32 FFI, CSV) |
| 2 | `scripts/test_m99_variant_match_and_fixes.ps1` | 0 | `passed=5 failed=0` (`variant`/`match`, `csv.ydv`, `$match123`, `code=8`) |
| 3 | `scripts/test_m98_for_in_parity.ps1` | 0 | `passed=3 failed=0` (`for-in` range & `array<T>`) |
| 4 | `scripts/test_m97_unified_parity.ps1` | 0 | `passed=5 failed=0` (strings, `emit`/`say`, `array<T>`, `record`) |
| 5 | `scripts/test_m96_unified_compiler.ps1` | 0 | `passed=6 failed=0` (default IR, `code=24`, spill, `ALLOCA`, `.bss`) |
| 6 | `scripts/test_m95_production_backend.ps1` | 0 | `passed=4 failed=0` |
| 7 | `scripts/test_m94_native_backend.ps1` | 0 | `passed=6 failed=0` |
| 8 | `scripts/test_m92_language.ps1` | 0 | `PASS=15 FAIL=0` |
| 9 | `scripts/test_m91_tensor_matmul.ps1` | 0 | `4 PASSED, 0 FAILED` |
| 10 | `scripts/test_m90_agke.ps1` | 0 | `7 PASSED, 0 FAILED` |
| 11 | `scripts/test_m90_cb_srcpp.ps1` | 0 | `4 PASSED, 0 FAILED` |
| 12 | `scripts/test_m90_modules.ps1` | 0 | `10 PASSED, 0 FAILED` |
| 13 | `scripts/test_m90_pcc.ps1` | 0 | `8 PASSED, 0 FAILED` |
| 14 | `scripts/test_m88_completion.ps1` | 0 | `ALL M88 COMPLETION TESTS PASSED` |
| 15 | `scripts/test_p17_ecosystem.ps1` | 0 | `ALL P17 ECOSYSTEM TESTS PASSED` |
| 16 | `scripts/verify_qnmf_finite_difference.ps1` | 0 | `PASSED (Exit 0)` |
| 17 | `scripts/test_p13_qnmf_dynamic_slots.ps1` | 0 | `qnmf_p13 exit=0` |
| 18 | `scripts/test_p14_qnmf_advanced.ps1` | 0 | `qnmf_p14 exit=0` |
| 19 | `scripts/benchmark_qnmf_fair_controlled.ps1` | 0 | `PASSED (Exit 0)` |

## Phase J Performance & Resource Measurements (5 Runs)
- **Unified IR `Tensor2D` 10k 2×2 Matmul Build:** `96.41, 29.9, 28.68, 30.65, 33.01` ms (**median = `30.65 ms`**), PE size = **`10,752` bytes**.
- **Unified IR `Tensor2D` 10k 2×2 Matmul Execution:** `333.64, 245.02, 244.98, 244.52, 241.92` ms (**median = `244.98 ms`**).
