# Native Regression & Security Evidence Report

**Date:** 2026-12-05  
**Runner:** [tests/qadav_ci_runner.ydv](file:///c:/Users/avnis/Downloads/Qadav/tests/qadav_ci_runner.ydv) + [tests/qadav_native_suite.ydv](file:///c:/Users/avnis/Downloads/Qadav/tests/qadav_native_suite.ydv)

| Gate ID | Coverage | Command | Expected | Actual | Exit Code | Verification Type |
|---|---|---|---|---|---:|---|
| `CI-01` | Generics (`>>`/`>>>`), `match`, `Option<T>`, `Result<T, E>`, `MemTracker`, `ProvPtr` fast-path, `SafeBuffer`, `QRegion`, `AutoHeap` GC, 4-thread `CreateThread` + 40k atomics, 25/25 patents, `QNMF-v5` vs `NativeTransformer` | `bin\qadav_test_suite.exe` | `rc=0` | `[PASS]` all checks | `0` | Compile + Runtime + Concurrency + Benchmark |
| `CI-02` | Developer tools (`qyn_cli`, `qadav_lsp`, `qadav_dbg`, `qpk`) + `qyn_cli doctor` | `bin\qyn_native.exe tools\*.ydv --ir-backend` | `rc=0` | `[PASS] CI-02` | `0` | Compile + Runtime |
| `CI-03` | 8 Negative compile-time diagnostics (`code=2, 4, 5, 10, 17, 19, 21, 22`) | `bin\qyn_native.exe` via `CreateProcessA` | Exact error codes | `[PASS] CI-03` | `0` | Negative Compile-Time |
| `CI-04` | Array OOB + `--mem-debug` null, negative-offset, and `ptr+off` overflow traps | `bin\_ci_tmp.exe` | `rc=99` trap | `[PASS] CI-04` (`rc=99`) | `0` | Fault-Injection |
| `CI-05` | PE32+ `--dll` + `export process` | `bin\qyn_native.exe ... --dll --ir-backend` | `rc=0` | `[PASS] CI-05` | `0` | Compile + PE32+ Link |
| `CI-06` | `stdlib/json.ydv`, `stdlib/csv.ydv`, `internal/qadav_native/sha3.ydv` FIPS-202 KAT | `bin\_ci_tmp.exe` | `rc=0` | `[PASS] CI-06` | `0` | Compile + Runtime Crypto KAT |
