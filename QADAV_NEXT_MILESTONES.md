# Qadav (`.ydv`) — Next Engineering Milestones

Prioritized, dependency-ordered milestones to close the remaining verified gaps without compromising `EXT_CORE_FILES=0` or regression stability.

---

## Milestone N1 — Strict `text` vs `raw_ptr` Type Separation (Safety Closure)
- **Closes:** `REM-01`, `REM-03`
- **Scope:**
  1. Split Win32 pointer types (`ptr` / `raw_ptr` `qtype=3`) from UTF-8 string handles (`text` `qtype=4`) in `compiler/qyn_native.ydv` (`_ir_be_type_compat`, declaration signatures).
  2. Update `stdlib/filesystem.ydv`, `stdlib/http.ydv`, and `tools/*.ydv` to use explicit pointer/null conversions (`text_is_null(s)` / `ptr_to_text(...)`) instead of implicit `text = int64`.
  3. Require `--check` to emit an explicit error (or match `--ir-backend` diagnostics identically) when `_qyn_is_ir_compatible == 0`, and pass `--ir-backend` in `tools/qyn_cli.ydv check`.
- **Acceptance Criteria:**
  - `text s = 123;` and `s = 123;` both fail `--check` & `--ir-backend` with `code=10`.
  - Zero divergence between `--check` and `--check --ir-backend` across all `stdlib/`, `internal/`, and `tests/`.

---

## Milestone N2 — Arithmetic & Lexer Hardening
- **Closes:** `REM-04`, `REM-09`, `REM-11`
- **Scope:**
  1. Add hex integer literals (`0x...`) and `.5` / `1.` float forms (while preserving statement terminator `.` disambiguation via lookahead) in `qyn_lex`.
  2. Document or add guarded runtime traps for `x / 0` and `INT64_MIN / -1` instead of raw Win64 SEH exceptions, and define/mask `shift >= 64` explicitly per spec.
  3. Populate `.reloc` blocks (or strip `IMAGE_DLLCHARACTERISTICS_DYNAMIC_BASE` only if needed—prefer clean populated `.reloc` + `0x8160` ASLR on all Win64 images).
  4. Remove the `260 KB` import-scan cap in `tools/qadav_build.ydv` and support `-I <dir>` forwarding in `tools/qyn_cli.ydv`.
- **Acceptance Criteria:**
  - Regression tests verify hex literals, guarded division traps, and >260 KB multi-file incremental invalidation.

---

## Milestone N3 — Real Linux ELF64 & macOS Mach-O 64 Compiler Backends + PAL
- **Closes:** `REM-02`, `REM-08`
- **Scope:**
  1. Abstract Windows-only Win32 imports (`stdlib/filesystem.ydv`, `stdlib/time.ydv`, `stdlib/http.ydv`, `stdlib/concurrency.ydv`) behind a target-selectable `stdlib/pal/` layer (`pal_win64.ydv`, `pal_linux_x64.ydv`, `pal_darwin_x64.ydv`).
  2. Connect `compiler/qyn_regalloc.ydv` to System V AMD64 ABI (`RDI, RSI, RDX, RCX, R8, R9` + `XMM0..XMM7`) alongside Win64 ABI (`RCX, RDX, R8, R9`), and wire unified IR codegen directly into full multi-function ELF64 (`PT_LOAD` + dynamic/syscall) and Mach-O 64 (`>= 4 KB` code) emitters.
- **Acceptance Criteria:**
  - `qyn_cli build examples/real_apps/app01_cli_calc.ydv --target linux-x64` produces a real compiled ELF64 executable running on `ubuntu-latest` CI.
  - Same for `app01_cli_calc.ydv --target darwin-x64` on `macos-15-intel` CI.

---

## Milestone N4 — `internal/qadav_native/` Cleanup & True Implementation of 9 Partial Patents
- **Closes:** `REM-06`, `REM-07`
- **Scope:**
  1. Port or archive the `37` historical `internal/qadav_native/*.ydv` modules so every retained module passes `qyn_native --check --ir-backend`.
  2. Replace the `9` Partial/proxy checks in `tests/test_25_patents_full.ydv` (`#2` Prime, `#3` Quasinary, `#4` CIR, `#6` QEEH Hamiltonian, `#11` QERA trace, `#14` CB-SRCPP scoped recall, `#23` RSCA boot attestation, `#24` CTSA IR type attestation, `#25` PCC proof check) with real, non-trivial implementations and adversarial tests.
- **Acceptance Criteria:**
  - `100%` of retained `internal/qadav_native/*.ydv` files pass `--check --ir-backend`.
  - Patent audit advances honestly beyond `16/25` Verified without proxy arithmetic.

---

## Milestone N5 — Scientific QNMF Architecture Investigation & Real Benchmark Validation
- **Closes:** `REM-05`
- **Scope:**
  1. Diagnose and fix why `NO_FWHT` outperformed `QNMF_V7_FULL` (`4.92%` vs `4.22%` on `BENCH_B`) and why `NativeTransformer` beat `QNMF-v7` on Causal LM (`BENCH_A` and `BENCH_B`).
  2. Add explicit `VirtualFree` destructors (`qv7_free`, `qv8_free`) to eliminate the `159 MB` allocation leak in multi-seed test suites.
  3. Add non-synthetic held-out character/byte-level language-modeling benchmarks (e.g., real Qadav source/text prediction) with strict statistical reporting (`mean +/- std`, FLOPs, peak RAM, zero oracle shortcuts).
- **Acceptance Criteria:**
  - Measurable improvement or honest architectural pivot backed by non-synthetic held-out benchmarks and bounded `< 64 MB` RSS.

---

## Milestone N6 — External HTTPS & Public Registry Verification (`AETHER` Integration Readiness)
- **Closes:** `REM-10`
- **Scope:**
  1. Add a reproducible local root-CA + TLS 1.2/1.3 test server suite (or live public endpoint health check in CI) validating end-to-end CRL/chain/SAN checks.
  2. Once Milestones N1–N4 pass cleanly, integrate Qadav (`compiler/` + hardened `stdlib/` + verified `QNMF` / memory pools) as an auditable module in the AETHER cognitive runtime.
