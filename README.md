# Qadav (`.ydv`)

**Qadav** is an independent, self-hosted, zero-libc, security-focused systems and AI programming language compiling directly to native Windows x64 PE32+ executables via its Unified IR backend (`--ir-backend`).

## Repository Layout

- `compiler/` — Self-hosted Qadav compiler (`qyn_native.ydv`, `qyn_ir.ydv`, `qyn_regalloc.ydv`, `qyn_linker.ydv`, `qyn_incremental.ydv`).
- `stdlib/` — Native standard library (`memory.ydv`, `automem.ydv`, `concurrency.ydv`, `option.ydv`, `result.ydv`, `json.ydv`, `csv.ydv`, `avx2_ai.ydv`, `qnmf_v5.ydv`, `transformer_native.ydv`, `patents_ext.ydv`, etc.).
- `tests/` — Pure-Qadav native verification and benchmark suite (`tests/qadav_native_suite.ydv`).
- `tools/` — Native developer tools (`qyn_cli.ydv`, `qadav_lsp.ydv`, `qadav_dbg.ydv`, `qpk.ydv`).
- `docs/` — Language specification, Study & Usage Guide, Benchmark Comparison Report, Patent Matrix, Progress Ledger, and consolidated `MILESTONE_ARCHIVE.md`.
- `bootstrap/` — Verified Stage 0 seed and manifest.
- `scripts/` — Reproducible 3-stage bootstrap (`bootstrap.ps1`).

## Quick Start

```powershell
# 1. Compile and run the pure-Qadav native test & benchmark suite
.\bin\qyn_native.exe tests\qadav_native_suite.ydv -I stdlib --ir-backend -o bin\qadav_test_suite.exe
.\bin\qadav_test_suite.exe

# 2. Compile a program with native memory-safety diagnostic guards
.\bin\qyn_native.exe your_program.ydv -I stdlib --ir-backend --mem-debug -o your_program.exe
```

## Documentation

- [Study & Usage Guide](file:///c:/Users/avnis/Downloads/Qadav/docs/QADAV_STUDY_AND_USAGE_GUIDE.md)
- [Benchmark & Language Comparison Report](file:///c:/Users/avnis/Downloads/Qadav/docs/QADAV_BENCHMARK_AND_COMPARISON_REPORT.md)
- [Language Specification](file:///c:/Users/avnis/Downloads/Qadav/docs/QADAV_LANGUAGE_SPEC.md)
- [Patent Implementation Matrix (25/25 Software Verified)](file:///c:/Users/avnis/Downloads/Qadav/docs/PATENT_IMPLEMENTATION_MATRIX.md)
- [Progress Ledger](file:///c:/Users/avnis/Downloads/Qadav/docs/PROGRESS_LEDGER.md)
- [Consolidated Milestone Archive (M89–M122)](file:///c:/Users/avnis/Downloads/Qadav/docs/MILESTONE_ARCHIVE.md)
