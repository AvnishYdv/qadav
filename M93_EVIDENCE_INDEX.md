# M93 Evidence Index

| Component / Check | Artifact / Command | Observed Result |
|---|---|---|
| 4-Stage Bootstrap | `bin/qyn_native.exe` -> `S1`..`S4` | `MATCH_ALL=True`, `E03EE1A4A606FF7AA8C7115F9F5FC5FDE95B3388F91D0088C07AA0F526703C3D` |
| `for-in` Borrow-Lock Guard | `arr_push(a, 4)` inside `for x in a` | `for_mut_rc=19` (compile-time rejection) |
| 1,000-Function Scale Test | `1,000` processes compiled + run | `compile=0, run=0, ms=145` |
| Typed Native IR & Optimizer | `compiler/qyn_ir.ydv` | `vrc=0, before=6, after=2, chg=6, errs=(2,3,4,5)` |
| Linear-Scan RegAlloc + PE32+ | `compiler/qyn_regalloc.ydv` | `peak_live=4, spills=2, code_len=167, standalone_pe_exit=42` |
| CPUID + Constant Folding | `cpuid_leaf1_ecx()`, `cpuid_leaf7_ebx()`, `(10+20)*3-48` | `avx=1, fma=1, avx2=1, cf=42, cpuid_run=0` |
| Incremental Cache | `compiler/qyn_incremental.ydv` | `hit1=1, miss_dep=0, miss_ver=0, miss_corrupt=0` |
| 6 M93 Real Native Apps | `examples/m93_apps/o1..o6` | `6/6` `compile=0, run=0`, `tmp_o6_out_exit=42` |
| M90–M92 Regression | `test_m92_language.ps1` (`15/15`), `test_m91_tensor_matmul.ps1` (`4/4`), `test_m90_*` (`4/4, 7/7, 8/8, 10/10`) | All `rc=0`, `0` failures |
