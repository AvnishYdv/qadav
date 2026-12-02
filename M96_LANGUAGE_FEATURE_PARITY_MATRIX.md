# M96 Language Feature Parity Matrix

**Milestone:** M96 — Unified Native Compiler, Complete Language Feature Parity & Self-Hosted Execution  
**Compiler:** `bin/qyn_native.exe` (`SHA256 = 3E66AB39C91A89941216BD5D310C0728246E36530780D1F4ACCFAFB87D5EB515`)  

## 1. Unified IR Backend vs Legacy Emitter Parity

| Feature / Construct | Legacy Emitter (`--legacy-emitter`) | Unified IR Backend (Default) | M96 Status | Notes |
|---|---|---|---|---|
| `process` / `int64` / `yield` | Yes | Yes | **PARITY** | Verified via `p1.ydv` (`exit=89`) and `50`-fn benchmark |
| Arithmetic (`+`, `-`, `*`, `/`, `%`) | Yes | Yes | **PARITY** | Verified in M95 & M96 differential tests |
| Bitwise (`&`, `\|`, `^`, `<<`, `>>`) | Yes | Yes | **PARITY (NEW M96)** | `<<` (`46->11`) and `>>` (`47->12`) lowered in `_ir_be_expr` |
| Comparisons (`==`, `!=`, `<`, `>`, `<=`, `>=`) | Yes | Yes | **PARITY (NEW M96)** | `!=` (`35`), `<=` (`38`), `>=` (`39`) lowered via `CMP` + `XOR 1` |
| Control Flow (`when`/`otherwise`, `cycle`) | Yes | Yes | **PARITY** | Nested blocks & loop-aware live ranges |
| Loop Jumps (`break`, `continue`) | Yes | Yes | **PARITY (NEW M96)** | `break` (`91`) -> `bh+2`, `continue` (`92`) -> `bh` via `st+104`/`st+112` |
| Function Calls & Recursion (6-arg Win64 ABI) | Yes | Yes | **PARITY** | `sum6(...) + fib(6)` verified (`exit=89`) |
| `ALLOCA` / `LOAD` / `STORE` | N/A | Yes | **IR-ONLY+** | 2KB dynamic `ALLOCA` verified (`exit=42`) |
| `record`, `variant`, `array`, `tensor`, `for-in`, `say`, `import`, `declare`, `--dll` | Yes | Explicit `code=24` (`--ir-backend`) / Routed cleanly | **EXPLICIT GUARD** | `_qyn_is_ir_compatible(ctx)` checks token kinds and exact 2-byte prefix for `for`/`say`/`array`/`import`/`tensor`/`declare`; returns `code=24` on `--ir-backend` without silent fallback |

## 2. Verification Evidence
- `scripts/test_m96_unified_compiler.ps1` TEST 1 (`b=(0,0) exit=(89,89)`, `[IR-BACKEND]` confirmed).
- `scripts/test_m96_unified_compiler.ps1` TEST 2 (`rc=24` on `record Pair` with `--ir-backend`).
