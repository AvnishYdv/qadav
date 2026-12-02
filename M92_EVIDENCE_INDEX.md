# M92 Evidence Index

| Item | Artifact / Command | Observed Result |
|---|---|---|
| Compiler Capacity Fix | `compiler/qyn_native.ydv` (`ctx` 16MB, `12000000` stack) | `cap300_rc=0` (+300 extra functions) |
| 4-Stage Bootstrap | `bin/qyn_native.exe` -> `S1` -> `S2` -> `S3` -> `S4` | `MATCH_ALL=True`, `975D545B33F03726F48D7D50AC078E9A58B70CC1587296F8493934851DB49693` |
| M92 Language & Stress Suite | `scripts/test_m92_language.ps1` | `PASS=15 FAIL=0` |
| 7 Real Software Apps | `examples/m92_apps/p1..p7` | `7/7` `compile=0 run=0` |
| Selfhost Parity | `bin/qyn_native.exe selfhost/ast_nodes.ydv --check` & `selfhost/checker.ydv --check` | `ast=0`, `chk=0` |
| Generic vs Concrete Benchmark | `2,000,000` calls `id_i64` vs `id_gen<int64>` | `conc_ms=0`, `gen_ms=15`, `s1=s2=1999999000000` |
| M91 Regression | `scripts/test_m91_tensor_matmul.ps1` | `4 PASSED, 0 FAILED` (`rc=0`) |
| M90 Regression | `test_m90_cb_srcpp.ps1`, `agke`, `pcc`, `modules` | `4/4`, `7/7`, `8/8`, `10/10` (`rc=0`) |
| M88 & P17 Regression | `test_m88_completion.ps1`, `test_p17_ecosystem.ps1` | `PASS` (`rc=0`) |
| Progress Ledger | `docs/PROGRESS_LEDGER.md` | `M92 = 92.55%` |
