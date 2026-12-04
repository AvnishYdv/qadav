# M119-C — Windows x64 ASan / TSan Binary Instrumentation Feasibility Audit

**Date:** 2026-12-04  
**Milestone:** M119 (`M119-C`)  
**Status:** **BLOCKED / NOT IMPLEMENTED** (honest audit; no fake sanitizer claims)

## 1. Host Toolchain & Compiler Architecture Inspection

Inspected host environment (`Windows 10/11 x64`) and Qadav compiler sources (`compiler/*.ydv`):
- `cl.exe` (MSVC): **not installed**
- `gcc.exe` / `g++.exe` (MinGW): **not installed**
- `link.exe` (MSVC linker): **not installed**
- `clang.exe` (`23.1.4`, `x86_64-pc-windows-msvc`) and `lld.exe`: installed
  - `clang_rt.asan_dynamic-x86_64.dll` / `.lib` exist in LLVM 23 `lib/clang/23/lib/windows/`.
  - **No TSan runtime library exists** for `x86_64-pc-windows-msvc` in LLVM 23 (ThreadSanitizer is unsupported on Windows x64).
- `compiler/*.ydv` contains **zero** sanitizer instrumentation passes (`asan`/`tsan`/`sanitizer` search returned 0 matches). Qadav compiles `.ydv` directly to standalone PE32+ x64 machine code via its own Unified IR, register allocator, and PE32+ linker without emitting C or LLVM IR.

## 2. Exact Blockers for ASan / TSan

1. **ASan (`BLOCKED / NOT IMPLEMENTED`):** Would require either (a) an LLVM IR / COFF object backend linking against MSVC CRT + WinSDK + `clang_rt.asan_dynamic-x86_64.lib` (MSVC/WinSDK are absent on this host), or (b) a native Qadav shadow-memory allocator (`VirtualAlloc` 1/8 shadow), redzone padding, and per-load/store shadow checks emitted in `compiler/qyn_native.ydv` / `compiler/qyn_ir.ydv`. Neither is implemented in M119.
2. **TSan (`BLOCKED / UNSUPPORTED ON WINDOWS x64`):** LLVM itself provides no `tsan` runtime on Windows x64, and Qadav has no happens-before vector-clock instrumentation pass.

## 3. Existing Native Memory & Concurrency Safety Verification (Non-Sanitizer)

While ASan/TSan binary instrumentation is `BLOCKED / NOT IMPLEMENTED`, Qadav's native compile-time and runtime safety mechanisms remain verified:
- Array bounds-trap stub (`M119_NEG_Array_Bounds_Trap` trapped at runtime `rc=99`).
- `scripts/test_m116_phase0d.ps1`: SafeBuffer UAF/double-free/OOB/transfer, AutoHeap GC cycles/roots/overflow, and dual-worker `CreateThread` atomic contention (`7/7 PASS`).
