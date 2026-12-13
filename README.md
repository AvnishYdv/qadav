# Qadav (`.ydv`)

**Qadav** is an independent, self-hosted, zero-libc, security-focused systems and AI programming language compiling directly to native Windows x64 PE32+ executables (plus freestanding Linux ELF64 / macOS Mach-O 64 payload container emitters) via its Unified IR backend (`--ir-backend`).

- **Zero External Core Dependencies:** `compiler/`, `stdlib/`, `tools/`, `internal/`, and `.github/` contain **0** C, C++, Go, Python, or PowerShell source dependencies.
- **Self-Hosting Fixed-Point Verified:** 3-stage bootstrap (`Stage1 == Stage2 == Stage3`, `1,185,792 B`, SHA3-256 verified, both `--self-host` and SHA-256-verified `--from-seed`).
- **Memory-Safe & Security-Hardened:** Compile-time ownership/borrow/escape checks (`code=16, 17, 19, 25, 26`) + runtime bounds traps (`rc=99`), `--mem-debug` guard pages, `QRegion` arena, `QSlab` generation-tagged slab pool, `SafeBuffer`, `MemTracker` + `ProvPtr`, `AutoHeap` tracing/RC GC, and PE32+ `HIGH_ENTROPY_VA | DYNAMIC_BASE | NX_COMPAT` (`0x8160`).
- **Native AI & Cryptography:** Built-in `QNMF-v8+` (`SGR-SM` continual memory, `AMDER` adaptive depth, `ECRA` OOD abstention, `QERA` hardware SHA3-256 step attestation), AVX2/FMA kernels, RFC 8032 Ed25519 (`BCryptGenRandom` CSPRNG + secret zeroization), and NIST FIPS-202 hardware-rotated SHA3-256.

---

## Repository Layout

- `compiler/` — Self-hosted Qadav compiler (`qyn_native.ydv`, `qyn_ir.ydv`, `qyn_regalloc.ydv`, `qyn_linker.ydv`, `qyn_incremental.ydv`).
- `stdlib/` — 48 pure-Qadav standard library modules (`memory.ydv`, `automem.ydv`, `concurrency.ydv`, `option.ydv`, `result.ydv`, `json.ydv`, `csv.ydv`, `http.ydv`, `time.ydv`, `filesystem.ydv`, `string.ydv`, `statistics.ydv`, `linear_algebra.ydv`, `ed25519.ydv`, `semver.ydv`, `map.ydv`, `set.ydv`, `vec.ydv`, `sort.ydv`, `graph.ydv`, `math.ydv`, `avx2_ai.ydv`, `qnmf_v6.ydv`, `qnmf_v8.ydv`, `qnmf_agent.ydv`, `qnmf_p9_research.ydv`, `patents_ext.ydv`, etc.).
- `tools/` — Pure-Qadav native developer tools:
  - `qadav_boot.ydv` (`bin/qadav_boot.exe`) — Stage0-independent & SHA-256-verified Stage0-seed 3-stage bootstrapper
  - `qadav_build.ydv` (`bin/qadav_build.exe`) — Incremental manifest & recursive local-import cache (`--check-only`, `--build`, `--clean`)
  - `qyn_cli.ydv` (`bin/qyn_cli.exe`) — Unified CLI (`new`, `init`, `build`, `run`, `test`, `bench`, `check`, `clean`, `version`, `doctor`)
  - `qpk_cli.ydv` (`bin/qpk.exe`) — Package, SemVer resolver, Ed25519 keyring & `QPK2` SHA3-256 lockfile manager (`init`, `keygen`, `key`, `sign`, `publish`, `install`, `update`, `lock`, `verify`, `rollback`, `recover`, `serve`, `cache`)
  - `qadav_lsp.ydv` (`bin/qadav_lsp.exe`) — JSON-RPC 2.0 Language Server (`textDocumentSync:2`, `workspace/symbol`, UTF-16, Unicode `⟦ ⟧` + `/* */` formatting, `codeAction`, `rename`, `references`)
  - `qadav_dbg.ydv` (`bin/qadav_dbg.exe`) — Native Win64 hardware debugger (`.qdbg v2`, dynamic `.text` RVA, `b`/`bl`/`del`/`clear`/`c`/`s`/`n`/`finish`/`bt`/`locals`/`p`)
- `tests/` — Verification, security audit, Area A–G hardening regressions, and AI evaluation suites.
- `examples/real_apps/` — 14 real-world source programs (`app01_cli_calc.ydv`–`app13_qnmf_ai_pipeline.ydv`, including `app04_math_mod.ydv` helper).

---

## How to Use Qadav

### 1. Compile & Run a Program
```cmd
:: Compile with Unified IR backend
bin\qyn_native.exe examples\real_apps\app01_cli_calc.ydv -I stdlib --ir-backend -o bin\app01.exe
bin\app01.exe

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
bin\qyn_cli.exe run examples\real_apps\app01_cli_calc.ydv
bin\qyn_cli.exe check examples\real_apps\app01_cli_calc.ydv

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
:: 1. 3-Stage Self-Hosting Bootstrap (Stage0-independent & SHA256-verified Seed)
bin\qadav_boot.exe --self-host
bin\qadav_boot.exe --from-seed

:: 2. Full 11-Gate CI & Regression Runner (Core, Tools, Diagnostics, Traps, DLL, SHA3, Imports, Optimizer, TLS, Vulkan/AVX2)
bin\qadav_ci_runner.exe

:: 3. Standard Library Verification (12/12 verify + Mission 3 audit + Area C hardening)
bin\qadav_stdlib_verify.exe
bin\qyn_native.exe tests\test_stdlib_audit_mission3.ydv -I stdlib --ir-backend -o bin\_m3.exe && bin\_m3.exe
bin\qyn_native.exe tests\test_area_c_stdlib_hardening.ydv -I stdlib -I internal\qadav_native --ir-backend -o bin\_c.exe && bin\_c.exe

:: 4. 100-Test Baseline Suite
bin\qyn_native.exe tests\qadav_100_tests.ydv -I stdlib -I internal\qadav_native --ir-backend -o bin\qadav_100_tests.exe && bin\qadav_100_tests.exe

:: 5. Zero-Loophole Security, Memory-Safety & Fuzz Audit (57/57 gates + 20/20 code=10 stress)
bin\qyn_native.exe tests\qadav_zero_loophole_audit.ydv -I stdlib -I internal\qadav_native --ir-backend -o bin\qadav_zla.exe && bin\qadav_zla.exe

:: 6. Ecosystem Closure (M5 QPK Security + M6 E2E + Area A/B/G/D/E/F Suites)
bin\qyn_native.exe tests\test_qpk_security_mission5.ydv -I stdlib -I tools --ir-backend -o bin\_m5.exe && bin\_m5.exe
bin\qyn_native.exe tests\test_ecosystem_closure_mission6.ydv -I stdlib -I internal\qadav_native --ir-backend -o bin\_m6.exe && bin\_m6.exe

:: 7. QNMF-v8+, QnmfAgent & Phase 9 Continual/Adaptive AI Evaluation
bin\qyn_native.exe tests\qnmf_v8_eval.ydv -I stdlib -I internal\qadav_native --ir-backend -o bin\qnmf_v8_eval.exe && bin\qnmf_v8_eval.exe
bin\qyn_native.exe tests\test_qnmf_agent_e2e.ydv -I stdlib -I internal\qadav_native --ir-backend -o bin\test_qag.exe && bin\test_qag.exe
bin\qyn_native.exe tests\test_p9_breakthrough.ydv -I stdlib -I internal\qadav_native --ir-backend -o bin\test_p9.exe && bin\test_p9.exe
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
