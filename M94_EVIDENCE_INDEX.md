# M94 Evidence Index

All claims in M94 are backed by directly executed commands and observed outputs:

| Evidence ID | Scope | Command / Artifact | Observed Result |
|---|---|---|---|
| `EV-M94-01` | M94 Native Backend Suite | `powershell -ExecutionPolicy Bypass -File scripts/test_m94_native_backend.ps1` | `passed=6 failed=0` (exit `0`): `qyn_ir` verifier/optimizer, `qyn_regalloc` differential unopt vs opt PE (`exit=42`, `bad_rc=-1`), PE32+ header & prologue `53565741544155554889e5`, `qyn_linker` multi-obj COFF (`linkedExit=42`, `dup=-2`, `undef=-3`, `bad=-1`), `--incremental` + `--budget`, `code=19` |
| `EV-M94-02` | Clean 4-Stage Bootstrap | `tmp_m94_boot/` `Stage0 -> Stage1 -> Stage2 -> Stage3` | `RC=(0,0,0)`, `SIZE=530944`, `MATCH_0123=True`, `SHA256=2AE5E735EBC5D424B8B8BC7020B71EDD760EA94401519451F3CA70722589F7EC` |
| `EV-M94-03` | Compiler Perf & Peak RAM | 5-run benchmark (`self`, `k1000`, `inc_cold`, `inc_hit`) | Self: `med=432.83 ms`, `P95=489.98 ms`, RAM `med=4.9 MB`, `P95=5.33 MB`; `1k`-fn: `med=193.43 ms`, `P95=248.15 ms`, RAM `med=5.06 MB`, `P95=5.16 MB`, `530,944 B`; Inc cold `358.03 ms` vs hit `49.72 ms` |
| `EV-M94-04` | M88–M92 Regression | 8 PowerShell suites (`test_m92`, `test_m91`, `test_m88`, `test_p17`, `test_m90_*`) | All 8 exited `0` (`M92=15/15`, `M91=4/4`, `M88=ALL PASSED`, `P17=ALL PASSED`, `AGKE=7/7`, `CB-SRCPP=4/4`, `Modules=10/10`, `PCC=8/8`) |
| `EV-M94-05` | QNMF 5-Seed & Fair Eval | `verify_qnmf_finite_difference`, `test_p13`, `test_p14`, `benchmark_qnmf_fair_controlled` | All 4 exited `0` (rel err `3.90580127675336E-11`, seeds `42,123,999,2026,7777` verified, `65.6x` memory reduction at `N=2048`) |
