# Native Regression & Historical M70–M118 Coverage Evidence

**Date:** 2026-12-05  
**Active Pure-Qadav Runner:** [tests/qadav_ci_runner.ydv](../tests/qadav_ci_runner.ydv) + [tests/qadav_native_suite.ydv](../tests/qadav_native_suite.ydv)

## 1. Current Pure-Qadav CI Gates (`CI-01..CI-06`, all `PASS`, `rc=0`)

- **`CI-01` (`qadav_native_suite.exe`):** Generics (`>>`/`>>>`), unbraced `match`, `Option<T>`, `Result<T, E>`, `MemTracker` + `ProvPtr` fast-path (`47 ms`), `SafeBuffer` tail canary, `QRegion`, `AutoHeap` cyclic GC, 4-thread `CreateThread` + `40,000` `atomic_add64`/`atomic_cas64`, 25/25 defensive patents, `QNMF-v5` vs `NativeTransformer`.
- **`CI-02` (Developer Tools):** Built `qyn_cli.exe`, `qadav_lsp.exe`, `qadav_dbg.exe`, `qpk.exe` and executed `qyn_cli.exe doctor` (`rc=0`).
- **`CI-03` (Negative Compile-Time Diagnostics):** Verified exact compiler exit codes `2, 4, 5, 10, 17, 19, 21, 22`.
- **`CI-04` (Memory Fault-Injection Traps):** Array OOB (`rc=99`) + `--mem-debug` null pointer (`rc=99`), negative offset (`rc=99`), and `ptr+off` overflow (`rc=99`).
- **`CI-05` (PE32+ DLL Export Validation):** Built `bin\_ci_tmp.dll`, parsed DOS `MZ`, `PE\0\0`, `AMD64` (`0x8664`), `IMAGE_FILE_DLL` (`0x2000`), `PE32+` (`0x020B`), DataDirectory[0] Export Table, Section RVA-to-FileOffset, `IMAGE_EXPORT_DIRECTORY`, EAT/ENT/EOT, and verified exported `"q_add\0"` name + non-zero `fn_rva`. *(Note: live `LoadLibraryA` invocation from `qadav_ci_runner.ydv` is `NOT IMPLEMENTED` because `LoadLibraryA` is not in `--ir-backend` IAT `0..18`.)*
- **`CI-06` (Stdlib & Crypto KAT):** Compiled & ran `json_validate`, `csv_count_fields`, and `sha3_test_entry()` FIPS-202 KAT (`rc=0`).

## 2. Historical M70–M118 Regression Coverage Matrix

| Historical Area | Old Test Available (Git `eb85c1d`) | Current Pure-Qadav Test | Executed | Evidence | Status |
|---|---|---|---|---|---|
| Lexer / Parser / Type Checker / Negative Diagnostics | `test_m116_phase0c.ps1`, `test_compiler_fuzzer.ps1` | `CI-03` (`code=2,4,5,10,17,19,21,22`) | Yes | `CI-03 PASS` | **VERIFIED** (core codes; 100-input fuzz corpus `NOT VERIFIED` in native runner) |
| Unified IR & Register Allocation | `test_m95_production_backend.ps1`, `test_m96_unified_compiler.ps1` | `qadav_boot.ydv` (`fns=252`) + `CI-01..06` | Yes | `Stage1==Stage2==Stage3` | **VERIFIED** |
| Native Linker & Multi-Object COFF | `test_m110_dll_gc_ckpt_avx2.ps1` | `qyn_linker.ydv` in `compiler/` | No (multi-obj `.obj` test removed) | Linker compiles in `qyn_native` | **NOT VERIFIED** (in native runner) |
| PE32+ EXE Generation | `test_m94_native_backend.ps1` | `CI-01..CI-06` | Yes | Native EXEs execute (`rc=0`/`99`) | **VERIFIED** |
| DLL Export (`.edata` / `q_add`) | `test_m110_dll_gc_ckpt_avx2.ps1` | `CI-05` binary PE32+/.edata check | Yes (static binary) | `[PASS] CI-05` | **PARTIAL** (static `.edata` verified; live `LoadLibraryA` `NOT IMPLEMENTED` in runner) |
| Generics (`>>`/`>>>`), `match`, `Option<T>`, `Result<T,E>` | `test_m118_generics_parity.ps1`, `test_m119_parity.ps1` | `CI-01` (`test_generics_and_match`) | Yes | `[PASS] Generics (>>/>>>)...` | **VERIFIED** |
| Runtime Memory Safety (`MemTracker`, `ProvPtr`, `SafeBuffer`, `QRegion`, `AutoHeap` GC, Array OOB) | `test_m116_phase0d.ps1`, `test_m120_adversarial.ps1`, `test_m121_*.ps1` | `CI-01` + `CI-04` | Yes | `[PASS] CI-01`, `[PASS] CI-04` | **VERIFIED** |
| SHA3-256 FIPS-202 KAT & JSON/CSV | `test_sha3_fips202.ps1`, `test_m116_phase0e.ps1` | `CI-06` | Yes | `[PASS] CI-06` | **VERIFIED** |
| Concurrency (`CreateThread`, `atomic_add64`, `atomic_cas64`) | `test_m116_phase0d.ps1`, `test_m121_concurrency.ps1` | `CI-01` (`test_concurrency`) | Yes | `4` threads, `40k` ops `PASS` | **VERIFIED** |
| Bootstrap Reproducibility | `scripts/bootstrap.ps1` | `tools/qadav_boot.ydv` | Yes | `Stage1==Stage2==Stage3` (`1,199,616 B`) | **VERIFIED** (with Stage 0 seed) |
| QNMF & Defensive Patents | `test_m116_phase0h_math.ps1`, `test_m122_*.ps1` | `CI-01` (`test_patents`, `run_benchmarks`) | Yes | `QNMF-v5 203ms vs TF 1844ms` | **VERIFIED** |
| Linux ELF64 / macOS Mach-O / Multi-Machine / QPU | `test_m103_ecosystem.ps1` | None (Win64 host only) | No | `WSL_RC=1` / no Apple/QPU hw | **BLOCKED** |
