# Qadav (`.ydv`)

**Qadav** is an independent, self-hosted, zero-libc, security-focused systems and AI programming language compiling directly to native Windows x64 PE32+ executables (plus cross-platform ELF64 / Mach-O 64 emission) via its Unified IR backend (`--ir-backend`).

- **Zero External Core Dependencies:** `compiler/`, `stdlib/`, `tools/`, `internal/`, and `.github/` contain **0** C, C++, Go, Python, or PowerShell source dependencies.
- **Self-Hosting Fixed-Point Verified:** 3-stage bootstrap (`Stage1 == Stage2 == Stage3`, `1,087,488 B`, SHA3-256 verified).
- **Memory-Safe & Security-Hardened:** Compile-time ownership/borrow/escape checks (`code=16, 17, 19, 25, 26`) + runtime bounds traps (`rc=99`), `--mem-debug` guard pages, `QRegion` arena, `QSlab` generation-tagged slab pool, `SafeBuffer`, `MemTracker` + `ProvPtr`, `AutoHeap` tracing/RC GC, and PE32+ `HIGH_ENTROPY_VA | DYNAMIC_BASE | NX_COMPAT` (`0x8160`).
- **Native AI & Cryptography:** Built-in `QNMF-v8+` (`SGR-SM` continual memory, `AMDER` adaptive depth, `ECRA` OOD abstention, `QERA` hardware SHA3-256 step attestation), AVX2/FMA kernels, and NIST FIPS-202 hardware-rotated SHA3-256.

---

## Repository Layout

- `compiler/` — Self-hosted Qadav compiler (`qyn_native.ydv`, `qyn_ir.ydv`, `qyn_regalloc.ydv`, `qyn_linker.ydv`, `qyn_incremental.ydv`).
- `stdlib/` — Native standard library (`memory.ydv`, `automem.ydv`, `concurrency.ydv`, `option.ydv`, `result.ydv`, `json.ydv`, `csv.ydv`, `http.ydv`, `sort.ydv`, `graph.ydv`, `math.ydv`, `avx2_ai.ydv`, `qnmf_v6.ydv`, `qnmf_v8.ydv`, `qnmf_p9_research.ydv`, `patents_ext.ydv`, etc.).
- `tools/` — Pure-Qadav native developer tools:
  - `qadav_boot.ydv` (`bin/qadav_boot.exe`) — 3-stage self-hosting bootstrapper
  - `qyn_cli.ydv` (`bin/qyn_cli.exe`) — Unified CLI (`run`, `check`, `test`, `bench`, `doctor`)
  - `qpk_cli.ydv` (`bin/qpk.exe`) — Package & SHA3-256 lockfile manager (`init`, `lock`, `verify`)
  - `qadav_lsp.ydv` (`bin/qadav_lsp.exe`) — JSON-RPC 2.0 Language Server
  - `qadav_dbg.ydv` (`bin/qadav_dbg.exe`) — `.qdbg` symbol & trap inspector
- `tests/` — Verification, security audit, and AI evaluation suites.
- `examples/real_apps/` — 13 real-world end-to-end applications (`app01`–`app13`).

---

## How to Use Qadav

### 1. Compile & Run a Program
```cmd
:: Compile with Unified IR backend
bin\qyn_native.exe examples\real_apps\app01_hello_cli.ydv -I stdlib --ir-backend -o bin\hello.exe
bin\hello.exe

:: Compile with --mem-debug (hardware guard-page fault injection)
bin\qyn_native.exe your_program.ydv -I stdlib --ir-backend --mem-debug -o bin\your_program.exe

:: Syntax / Semantic check only (no binary emitted)
bin\qyn_native.exe your_program.ydv -I stdlib --check

:: Emit a Windows DLL with .edata export table
bin\qyn_native.exe your_lib.ydv -I stdlib --ir-backend --dll -o bin\your_lib.dll
```

### 2. Use the Unified CLI (`qyn_cli.exe`) & Package Manager (`qpk.exe`)
```cmd
bin\qyn_cli.exe doctor
bin\qyn_cli.exe run examples\real_apps\app01_hello_cli.ydv
bin\qyn_cli.exe check examples\real_apps\app01_hello_cli.ydv

:: Package lockfile with hardware SHA3-256 attestation
bin\qpk.exe init
bin\qpk.exe lock
bin\qpk.exe verify
```

### 3. Language Quick Example (`hello.ydv`)
Qadav supports both ASCII syntax (`{ }`, `=`, `==`, `!=`, `<`, `>`, `+`, `-`, `*`, `/`) and Unicode syntax (`⟦ ⟧`, `↦`, `←`, `≡`, `≠`, `≺`, `≻`, `⊕`, `⊖`, `⊗`, `⊘`):
```qadav
import memory;

process main() -> int64 {
    QSlab slab = slab_new(64, 16);
    int64 ptr = slab_alloc(slab);
    when ptr <= 0 { yield 1; }
    slab_free(slab, ptr);
    slab_destroy(slab);
    emit "Qadav commercial runtime ready!\n";
    yield 0;
}
```

---

## Running All Verification & Test Suites

```cmd
:: 1. 3-Stage Self-Hosting Bootstrap (Stage1 == Stage2 == Stage3)
bin\qadav_boot.exe

:: 2. Full 11-Gate CI & Regression Runner (Core, Tools, Diagnostics, Traps, DLL, SHA3, Imports, Optimizer, TLS, Vulkan/AVX2)
bin\qadav_ci_runner.exe

:: 3. 12/12 Standard Library Verification
bin\qadav_stdlib_verify.exe

:: 4. 100-Test Baseline Suite
bin\qyn_native.exe tests\qadav_100_tests.ydv -I stdlib --ir-backend -o bin\qadav_100_tests.exe
bin\qadav_100_tests.exe

:: 5. Zero-Loophole Security, Memory-Safety & Fuzz Audit (55/55 gates + 20/20 stress)
bin\qyn_native.exe tests\qadav_zero_loophole_audit.ydv -I stdlib --ir-backend -o bin\qadav_zla.exe
bin\qadav_zla.exe

:: 6. QNMF-v8+ & Phase 9 Continual/Adaptive AI Evaluation
bin\qyn_native.exe tests\qnmf_v8_eval.ydv -I stdlib --ir-backend -o bin\qnmf_v8_eval.exe
bin\qnmf_v8_eval.exe

bin\qyn_native.exe tests\test_p9_breakthrough.ydv -I stdlib --ir-backend -o bin\test_p9.exe
bin\test_p9.exe
```

---

## Documentation

- [Complete Test, Security & Verification Report](docs/TEST_AND_VERIFICATION_REPORT.md)
- [Study & Usage Guide](docs/QADAV_STUDY_AND_USAGE_GUIDE.md)
- [Benchmark & Language Comparison Report](docs/QADAV_BENCHMARK_AND_COMPARISON_REPORT.md)
- [Language Specification](docs/QADAV_LANGUAGE_SPEC.md)
- [Patent Implementation Matrix](docs/PATENT_IMPLEMENTATION_MATRIX.md)
- [Progress Ledger](docs/PROGRESS_LEDGER.md)
- [Consolidated Milestone Archive (M89–M122)](docs/MILESTONE_ARCHIVE.md)
