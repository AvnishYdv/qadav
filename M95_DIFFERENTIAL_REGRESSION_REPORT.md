# M95 Differential & Regression Report

## 1. Differential Testing (Old Backend vs `--ir-backend` Opt vs `--ir-backend --no-opt`)
| Program | Features Exercised | Old Exit | IR-Opt Exit | IR-Unopt Exit | Status |
|---|---|---:|---:|---:|---|
| `p1.ydv` | 6-arg Win64 ABI (`sum6`), recursion (`fib(7)`), `cycle` loop (`loop_sum(6)`) | `70` | `70` | `70` | PASS |
| `p2.ydv` | `10` simultaneous live locals (spill/reload), nested calls `g(h(6,10))`, `&`/`^`, negative `(-5)+17` | `125` | `125` | `125` | PASS |

## 2. Full M88–M95 & QNMF Regression Results (All Executed Post-Final Edit)
| Suite | Exit Code | Result |
|---|---:|---|
| `scripts/test_m95_production_backend.ps1` | `0` | `passed=4 failed=0` |
| `scripts/test_m94_native_backend.ps1` | `0` | `passed=6 failed=0` |
| `scripts/test_m92_language.ps1` | `0` | `PASS=15 FAIL=0` |
| `scripts/test_m91_tensor_matmul.ps1` | `0` | `4 PASSED, 0 FAILED` |
| `scripts/test_m88_completion.ps1` | `0` | `ALL M88 COMPLETION TESTS PASSED` |
| `scripts/test_p17_ecosystem.ps1` | `0` | `ALL P17 ECOSYSTEM TESTS PASSED` |
| `scripts/test_m90_agke.ps1` | `0` | `7 PASSED, 0 FAILED` |
| `scripts/test_m90_cb_srcpp.ps1` | `0` | `4 PASSED, 0 FAILED` |
| `scripts/test_m90_modules.ps1` | `0` | `10 PASSED, 0 FAILED` |
| `scripts/test_m90_pcc.ps1` | `0` | `8 PASSED, 0 FAILED` |
| `scripts/verify_qnmf_finite_difference.ps1` | `0` | `PASSED` (`rel_err = 3.9058e-11`) |
| `scripts/test_p13_qnmf_dynamic_slots.ps1` | `0` | `PASSED` (5 seeds) |
| `scripts/test_p14_qnmf_advanced.ps1` | `0` | `PASSED` (5 seeds) |
| `scripts/benchmark_qnmf_fair_controlled.ps1` | `0` | `PASSED` (`98,304` params, 5 seeds) |
