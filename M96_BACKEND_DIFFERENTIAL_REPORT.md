# M96 Backend Differential Report

**Milestone:** M96  
**Comparison:** Default Unified IR Backend (`qyn_native.exe`) vs Legacy Direct Emitter (`--legacy-emitter`) vs Unoptimized IR (`--ir-backend --no-opt`)  

## 1. Differential Matrix

| Test Program | Default IR Exit | `--legacy-emitter` Exit | Unoptimized IR Exit | Result |
|---|---:|---:|---:|---|
| `p1.ydv` (`<<`, `>>`, `!=`, `<=`, `>=`, `break`, `continue`, `fib(6)`, `sum6`) | `89` | `89` | N/A | **EXACT MATCH** (`[IR-BACKEND]` confirmed) |
| `p50.ydv` (50 live variables + `add2(tot, 7)`) | `57` | `57` | N/A | **EXACT MATCH** (`[IR-BACKEND]` confirmed) |
| M95 Differential 1 (6-arg ABI, `fib`, `cycle`) | `70` | `70` | `70` | **EXACT MATCH** |
| M95 Differential 2 (10-live-var spill, nested calls, bitwise, negative) | `125` | `125` | `125` | **EXACT MATCH** |
| M94 `regalloc_run` Differential (`unopt` vs `opt`) | `42` | N/A | `42` | **EXACT MATCH** |

## 2. Output Size Comparison (`50`-fn Benchmark)
- Default Unified IR PE32+ (`b50_ir.exe`): **`9,728 B`** (`8,581 B` `.obj`)
- Legacy Direct Emitter (`b50_leg.exe`): **`530,944 B`** (**54.6x larger** fixed-buffer PE)
