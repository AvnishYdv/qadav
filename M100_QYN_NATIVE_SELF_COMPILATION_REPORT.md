# M100 `qyn_native.ydv` Self-Compilation Report

**Direct Test:** `.\bin\qyn_native.exe compiler\qyn_native.ydv --ir-backend -o tmp_self_ir.exe` → **`SELF_IR_RC=24`** (rejected cleanly by `_qyn_is_ir_compatible` without silent fallback).  
**Legacy Self-Compilation / 3-Stage Bootstrap:** **PASS** (`Stage1 == Stage2 == Stage3 = 6AF08D5B9A43F20CE31AB2C3BE3F47A070D2FE72A2FC59A6F75C905C18D1CC0B`, `1,055,232` B).

## 1. Source-Level Dependency Matrix for `compiler/qyn_native.ydv`

| Compiler Construct | Used in `qyn_native.ydv`? | Unified IR Support (M100) | Exact Blocker / Required Action |
|---|---|---|---|
| `process` / recursion / control flow | Yes (`196` procs) | **Supported** (up to `127` fns) | Raise `127`-fn / `64`-block / `680`-inst / `128 KB` `code_buf` limits |
| `int64`, `text`, `array<T>`, `record`, `variant`, `match`, `for-in` | Yes | **Supported** | Verified M97–M99 |
| `float64` + XMM + `Tensor2D` | Yes | **Supported (M100)** | Verified M100 |
| Generic `process<T>` | Yes | **Supported (M100)** | Generic `record<T>`/`variant<T>` still legacy-only |
| `declare` `KERNEL32` + `pe_get_byte` + `qadav_alloc` | Yes | **Supported (M100)** | `pe_set_byte`, `pe_set_u16`, `pe_set_u32`, `pe_set_u64` intrinsics still legacy-only |
| `logic` (`affirm` / `deny`, `k==65/66`) | Yes | **Legacy-Only** | Add `affirm`/`deny` (`1`/`0`) to `_ir_be_expr_p` |
| Patent keywords (`agke_*`, `pcc_*`, `recall_*`, `corrupt_*`, `ethical_*`, `reasoning_*`) | Yes | **Legacy-Only** | Lower or modularize patent runtime out of core compiler |
| `--dll` (`export process` `.edata`) | Yes | **Legacy-Only** | Add `.edata` emission to `qyn_linker.ydv` |

**Honest Conclusion:** `qyn_native.ydv` does **not** yet self-compile through the Unified IR backend (`SELF_IR_RC=24`); closing `pe_set_*` intrinsics, `affirm`/`deny`, patent modularization, and raising the `127`-fn / `680`-inst IR limits are the exact M101 blockers.
