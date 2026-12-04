# M120 — Native Debug Instrumentation (`--mem-debug` Mode)

**Date:** 2026-12-04  
**Milestone:** M120 (Phase 2)  
**File:** [qyn_native.ydv](file:///c:/Users/avnis/Downloads/Qadav/compiler/qyn_native.ydv)

## 1. Two Distinct Build Modes

1. **Normal Optimized Build (`--ir-backend`, default):**
   - `inc_ctx+16080 = 0`, `st+272 = 0`.
   - `_ir_be_emit_null_guard` returns immediately with **zero** extra IR instructions emitted.
   - Standard array bounds checking (`L8054-8071`, exit code `99`) remains active.
2. **Native Diagnostic / Instrumented Build (`--ir-backend --mem-debug`):**
   - CLI parses `--mem-debug` into `inc_ctx+16080 = 1` -> `ctx+312 = 1` -> `st+272 = 1`.
   - `_ir_be_emit_null_guard` emits inline IR checks (`pv < 1`) before:
     - `pe_get_byte(ptr, idx)`
     - `pe_set_byte`, `pe_set_u16`, `pe_set_u32`, `pe_set_u64`
     - `qadav_alloc(size)` (`_ir_be_alloc_heap`)
   - Failing checks branch deterministically to `__rt_bounds_trap` (`st+240`, exit code `99`) instead of dereferencing null/negative pointers or calling `VirtualAlloc(0)`.

## 2. Honest Scope (Not ASan)

- This is a **Qadav-native IR guard mode**, **not** LLVM AddressSanitizer (ASan) and **does not** claim ASan compatibility or full shadow-memory redzone instrumentation on arbitrary raw pointer arithmetic.
