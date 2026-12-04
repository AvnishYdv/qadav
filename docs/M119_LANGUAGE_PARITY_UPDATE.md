# M119 — Language Parity Update (Unified IR vs Legacy Emitter)

**Date:** 2026-12-04  
**Milestone:** M119  
**Baseline:** `d15e52a2a9d488f5e4d5db45c9fd93eb8115a97c`

## Summary of Parity Closures in M119

| Area | M118 Baseline Status | M119 Resolution | Evidence |
|---|---|---|---|
| Nested generic `>>` / `>>>` (`Box<Box<int64>>`, `Box<Box<Box<int64>>>`, `Box<Pair<int64, float64>>`) | **FAIL** (`REPRO_A_RC=23`, `_ir_be_parse_targs` checked `46` `<<` instead of `47` `>>`) | **CLOSED** (`compiler/qyn_native.ydv` L7367, L7375 changed `46` -> `47`) | `scripts/test_m119_parity.ps1` (`4/4` nested + right-shift `PASS`) |
| Unbraced `match` arms (`\| Case(v) => stmt;`) | **FAIL** (`UNBRACED_C=8`, `_ir_be_block` consumed subsequent arms & `}`) | **CLOSED** (`st+264` `arm_mode` stops before `\|` `43` or `}` `23`) | `scripts/test_m119_parity.ps1` (`3/3` unbraced/braced match `PASS`) |
| `stdlib/option.ydv` (`import option;`) under `--ir-backend` | **FAIL** (`B_NL_COMPILE=8`) | **CLOSED** (`opt_is_some`, `opt_is_none`, `opt_unwrap_or` on `Some`/`None`) | `scripts/test_m119_parity.ps1` (`M119_B_Stdlib_Option_Import` `PASS`) |
| Windows x64 ASan/TSan binary instrumentation (`M119-C`) | Not implemented | **BLOCKED / NOT IMPLEMENTED** (no MSVC/WinSDK CRT, no LLVM TSan on Windows x64, no PE32+ sanitizer pass) | `docs/M119_SANITIZER_AUDIT_REPORT.md` |
