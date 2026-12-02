# M97 Final Forensic Closure Report

**Milestone:** M97 — Unified IR Backend: Language-Parity Expansion & Legacy Emitter Retirement  
**Date & Environment:** 2026-12-02, Windows 10/11 x64 (`28d24c73374c9b93502d6b422f93159f4bf5e231`)  
**GitHub Actions Run:** `https://github.com/AvnishYdv/qadav/actions/runs/46873700297` (**10/10 steps PASS**)  

| Area | Before M97 | Implemented | Verified | Remaining limitations |
|---|---|---|---|---|
| String literals | Rejected by Unified IR (`k==3`, `code=24`) | `.rdata` escape decoding + `LEA_RDATA` (`op=22`) + COFF `REL32` | `test_m97` TEST 1 (`outMatch=True`) | Max `.rdata` buffer `65,536` B |
| `say` / `emit` | Rejected by Unified IR (`code=24`) | `emit`/`say` lowered to `__rt_say_cstr` & `__rt_say_i64` via `GetStdHandle`/`WriteFile` | `test_m97` TEST 1 (`outMatch=True`) | Qadav's native keyword is `emit`; `say` supported as Unified IR alias |
| `array<T>` | Rejected by Unified IR (`code=24`) | Heap-allocated `array<T>`, `arr_len`, `a[i]`, `a[i]=v`, OOB trap `99` | `test_m97` TEST 2–3 (`outMatch=True`, `rc=99`) | `for-in` loops still use legacy emitter |
| Record types | Rejected by Unified IR (`code=24`) | Pre-scanned record layout + `record_init` heap alloc | `test_m97` TEST 4 (`outMatch=True`) | Generic `record<T>` still uses legacy emitter |
| Field access | Rejected by Unified IR (`code=24`) | `p.f` & `p.f=v` (`soff` dot disambiguation + missing-field error) | `test_m97` TEST 4–5 (`missingFieldRc=8`) | Nested chained `a.b.c = v` assignment not yet lowered |
| Unified IR | Int64/calls/loops only | Precedence climbing, `LEA_RDATA`, `CALL_IAT`, `ADD(PTR,I64)`, `s2>=0` opt fix | `16/16` clean-clone suites `RC=0` | `variant`/`match`, `float64`, `declare`, `--dll` remain legacy |
| Native codegen | 1-import IAT (`ExitProcess`) | 4-import IAT + `LEA_RDATA` + `BR_COND` loop live-range fix | `test_m97`, `test_m96`, `test_m95`, `test_m94` PASS | `ir_codegen_x64` fixed 5 GPRs |
| Legacy emitter | Default for strings/arrays/records | Retired from strings/`emit`/`array<T>`/`record` | Differential `outMatch=True` | Retained for `variant`/`match`, generics, `float64`, FFI, `--dll`, patents |
| `.text` ceiling | `524,800` B (`512 KB`) | Lifted to `1,049,088` B (`1 MB`) | Self-hosts `1,055,232` B PE | Fixed 1 MB legacy PE cap until legacy emitter is fully retired |
| Bootstrap | 512 KB Stage 0 seed | 1 MB Stage 0 seed (`C7F9B7FD...`) + `Stage1==Stage2==Stage3` (`9B7ADC6C...`) | Clean-clone `scripts/bootstrap.ps1` PASS | Relies on tracked Stage 0 seed & PowerShell |
| CI | 9 steps (M96–M92 + QNMF) | Added `test_m97_unified_parity.ps1` (10 steps) | Run `46873700297` `10/10` PASS | Windows `windows-latest` runner |

**Final Verdict:** **`M97 VERIFIED`**
