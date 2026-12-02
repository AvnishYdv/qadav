# M95 Evidence Index

| ID | Artifact / Command | Observed Output |
|---|---|---|
| `EV-M95-01` | `powershell -ExecutionPolicy Bypass -File scripts/test_m95_production_backend.ps1` | `M95_PROD_SUMMARY passed=4 failed=0` (Exit `0`) |
| `EV-M95-02` | Clean 3-stage bootstrap (`tmp_m95_boot/`) | `MATCH_123=True`, `SHA256=A6EC42A7BC74170CBE0B01BBE1DF87560A09AFD24BCA6D55E358B047ECB3D718` |
| `EV-M95-03` | 5-run Perf & Peak RAM (`tmp_m95_perf/`) | Self: `548.04 ms` med / `7.97 MB` med; `--ir-backend` 50-fn: `67.4 ms` med / `4.81 MB` med, `.obj=4,195 B`, `.exe=5,632 B` |
| `EV-M95-04` | M88–M94 9 Regression Suites | All 9 exited `0` (`test_m94`, `test_m92`, `test_m91`, `test_m88`, `test_p17`, `test_m90_agke`, `test_m90_cb_srcpp`, `test_m90_modules`, `test_m90_pcc`) |
| `EV-M95-05` | QNMF 4 Suites | All 4 exited `0` (`verify_qnmf_finite_difference`, `test_p13`, `test_p14`, `benchmark_qnmf_fair_controlled`) |
