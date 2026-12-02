# M96-C1 Full Regression Report

**Tested Commit:** `def6805bea9b004396a077713fc5affe62d1dbcd`  
**Execution Environment:** Clean clone `C:\Users\avnis\Downloads\Qadav_clean_clone` after `scripts/bootstrap.ps1` (`2026-12-02`)  
**Raw Log Reference:** `task-74448` (`steps/74448/output.txt`)  

## 1. Full 15-Suite Clean-Clone Results

| Suite Script | Exact Command | Exit Code | Result Summary | Status |
|---|---|---:|---|---|
| `test_m96_unified_compiler.ps1` | `powershell -ExecutionPolicy Bypass -File scripts/test_m96_unified_compiler.ps1` | 0 | `passed=6 failed=0` | **PASS** |
| `test_m95_production_backend.ps1` | `powershell -ExecutionPolicy Bypass -File scripts/test_m95_production_backend.ps1` | 0 | `passed=4 failed=0` | **PASS** |
| `test_m94_native_backend.ps1` | `powershell -ExecutionPolicy Bypass -File scripts/test_m94_native_backend.ps1` | 0 | `passed=6 failed=0` | **PASS** |
| `test_m92_language.ps1` | `powershell -ExecutionPolicy Bypass -File scripts/test_m92_language.ps1` | 0 | `PASS=15 FAIL=0` | **PASS** |
| `test_m91_tensor_matmul.ps1` | `powershell -ExecutionPolicy Bypass -File scripts/test_m91_tensor_matmul.ps1` | 0 | `4 PASSED, 0 FAILED` | **PASS** |
| `test_m90_agke.ps1` | `powershell -ExecutionPolicy Bypass -File scripts/test_m90_agke.ps1` | 0 | `7 PASSED, 0 FAILED` | **PASS** |
| `test_m90_cb_srcpp.ps1` | `powershell -ExecutionPolicy Bypass -File scripts/test_m90_cb_srcpp.ps1` | 0 | `4 PASSED, 0 FAILED` | **PASS** |
| `test_m90_modules.ps1` | `powershell -ExecutionPolicy Bypass -File scripts/test_m90_modules.ps1` | 0 | `10 PASSED, 0 FAILED` | **PASS** |
| `test_m90_pcc.ps1` | `powershell -ExecutionPolicy Bypass -File scripts/test_m90_pcc.ps1` | 0 | `8 PASSED, 0 FAILED` | **PASS** |
| `test_m88_completion.ps1` | `powershell -ExecutionPolicy Bypass -File scripts/test_m88_completion.ps1` | 0 | `ALL M88 COMPLETION TESTS PASSED` | **PASS** |
| `test_p17_ecosystem.ps1` | `powershell -ExecutionPolicy Bypass -File scripts/test_p17_ecosystem.ps1` | 0 | `ALL P17 ECOSYSTEM TESTS PASSED` | **PASS** |
| `verify_qnmf_finite_difference.ps1` | `powershell -ExecutionPolicy Bypass -File scripts/verify_qnmf_finite_difference.ps1` | 0 | `rel_err=3.90580127675336E-11 < 1E-05` | **PASS** |
| `test_p13_qnmf_dynamic_slots.ps1` | `powershell -ExecutionPolicy Bypass -File scripts/test_p13_qnmf_dynamic_slots.ps1` | 0 | `qnmf_p13 exit=0 elapsedMs=2992` | **PASS** |
| `test_p14_qnmf_advanced.ps1` | `powershell -ExecutionPolicy Bypass -File scripts/test_p14_qnmf_advanced.ps1` | 0 | `qnmf_p14 exit=0 elapsedMs=1145` | **PASS** |
| `benchmark_qnmf_fair_controlled.ps1` | `powershell -ExecutionPolicy Bypass -File scripts/benchmark_qnmf_fair_controlled.ps1` | 0 | `PASSED (Exit 0)` | **PASS** |

**Total:** 15 / 15 suites **PASS**, 0 FAIL, 0 BLOCKED.
