# QADAV COMPILER VALIDATION

## 1. Test Suite Results (Observed Raw Runs)
| Test Suite | Target / Flags | Result | Raw Evidence |
|---|---|---|---|
| `tests/qadav_ci_runner.ydv` | `--ir-backend` | **PASS** | `CI-01..CI-11`, `CI_RC=0` |
| `tests/qadav_100_tests.ydv` | `--ir-backend` | **PASS** | `100/100`, `RUN=0` |
| `tests/qadav_stdlib_verify.ydv` | `--ir-backend` | **PASS** | `[PASS] ALL 12 STDLIB MODULES VERIFIED NATIVELY`, `RUN=0` |
| `tests/test_m123_closures.ydv` | `--ir-backend` | **PASS** | `RUN=0` |
| `tests/test_m123_closures_adv.ydv` | `--ir-backend` | **PASS** | `RUN=0` |
| `tests/test_m123_bom.ydv` | `--ir-backend` | **PASS** | `M123_BOM_PASS=1/1`, `RUN=0` |
| `tests/test_m123_lexer_arith.ydv` | `--ir-backend` | **PASS** | `RUN=0` |
| `tests/test_m124_6_opt_diff.ydv` | `--ir-backend` vs `--no-opt` | **PASS** | `RUN=42` on both `O2` and `O0` |
| `tests/test_m124_7_raii_adv.ydv` | `--ir-backend` & `--legacy-only-ir` | **PASS** | `M124_7_RAII_ADV_PASS=7/7`, `RUN=42` (both backends) |
| `tests/test_m124_7_memory_safety.ydv` | `--ir-backend` | **PASS** | `RUN=42` |
| `tests/test_m124_8_concurrency.ydv` | `--ir-backend` | **PASS** | `M124_8_CONCURRENCY_PASS=10/10`, `RUN=42` |
| `tests/test_m124_9_stdlib.ydv` | `--ir-backend` | **PASS** | `M124_9_STDLIB_PASS=20/20`, `RUN=42` |
| `tests/test_n1_*.ydv` & `test_n2_*.ydv` | `--ir-backend` | **PASS** | `10/10` (`BUILD=0`, `RUN=0`) |

## 2. Negative Compile-Time Gates (`CI-03`)
All 11 invalid programs are rejected at compile time with distinct error codes (`rc=2, 4, 5, 10, 16, 17, 19, 21, 22, 34, 35`) covering syntax errors, undeclared variables, arity mismatch, type mismatch, const assignment, mutable alias borrow conflict, unreachable/non-exhaustive match, use-after-move, UAF, and double-free. `CI-10` additionally rejects non-`Send`/`Sync` thread captures (`code=25`).

## 3. Malformed / Randomized Compiler Fuzzing
15 malformed/randomized `.ydv` inputs (`scratch/fuzz_compiler.py`, seed `12345`) compiled with `bin/qyn_native.exe --ir-backend`: `FUZZ_TOTAL=15 CRASHES=0` (clean exit codes `1, 2, 5, 10, 12, 17, 99` or `0` on valid OOB runtime-trap test).

## 4. 3-Stage Self-Hosting Bootstrap
- Command: `.\bin\qadav_boot.exe`
- Output: `BOOTSTRAP_MODE:STAGE0_INDEPENDENT`, `BOOTSTRAP_STAGE1_EQ_STAGE2_EQ_STAGE3_BYTES:1940992`, `BOOT_RC=0`.
