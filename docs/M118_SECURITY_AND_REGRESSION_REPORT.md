# M118 Phase 5 — Security, Regression & Bootstrap Report

**Compiler Binary (`bin/qyn_native.exe`):**  
`SHA256 = 1F50826ECB5341663F6F9DCC76416B715F28DF2D80AC734D2EAB51B4E2629B37` (`1,189,376` bytes, `[IR-BACKEND] fns=250`)  
**3-Stage Bootstrap (`scripts/bootstrap.ps1`):** `Stage1 == Stage2 == Stage3 = True` (`EXIT 0`)

---

## Post-Final-Edit Regression Suite Results

| Script | Result | Exact Counts | Exit Code |
|---|---|---|---:|
| [test_m118_generics_parity.ps1](file:///c:/Users/avnis/Downloads/Qadav/scripts/test_m118_generics_parity.ps1) | **PASS** | `5 passed, 0 failed` | `0` |
| [test_m116_phase0c.ps1](file:///c:/Users/avnis/Downloads/Qadav/scripts/test_m116_phase0c.ps1) | **PASS** | `37 passed, 0 failed` | `0` |
| [test_m116_phase0d.ps1](file:///c:/Users/avnis/Downloads/Qadav/scripts/test_m116_phase0d.ps1) | **PASS** | `7 passed, 0 failed` (`P0D_04c` dual-worker verified) | `0` |
| [test_m116_phase0e.ps1](file:///c:/Users/avnis/Downloads/Qadav/scripts/test_m116_phase0e.ps1) | **PASS** | `33 passed, 0 failed` | `0` |
| [test_m115_v1_release_audit.ps1](file:///c:/Users/avnis/Downloads/Qadav/scripts/test_m115_v1_release_audit.ps1) | **PASS** | `7 passed, 0 failed` (`qyn_cli`, `qadav_lsp`, `qadav_dbg`, `qpk`) | `0` |
| [test_m110_dll_gc_ckpt_avx2.ps1](file:///c:/Users/avnis/Downloads/Qadav/scripts/test_m110_dll_gc_ckpt_avx2.ps1) | **PASS** | `5 passed, 0 failed` (DLL `.edata`, multi-obj linker, GC, ckpt, AVX2) | `0` |
| [test_m103_ecosystem.ps1](file:///c:/Users/avnis/Downloads/Qadav/scripts/test_m103_ecosystem.ps1) | **PASS** | `6 passed, 0 failed` | `0` |

*Platform Security Caveat:* Windows x64 lacks TSan/ASan/Valgrind for Qadav PE32+ binaries; concurrency safety is verified by stress/contention tests (`P0D_04a/b/c`, MPMC `1000/1000`), not formal race-freedom proof.
