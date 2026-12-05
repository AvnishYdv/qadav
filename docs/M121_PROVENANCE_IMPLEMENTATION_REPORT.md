# M121-C — Pointer Provenance Propagation Report

**Date:** 2026-12-05  
**Suite:** [test_m121_provenance.ps1](file:///c:/Users/avnis/Downloads/Qadav/scripts/test_m121_provenance.ps1) (`2/2 PASS`)

## 1. Compiler vs. Value-Carrying Provenance Analysis

- **Win64 ABI Constraint:** In `compiler/qyn_native.ydv` and `compiler/qyn_regalloc.ydv`, raw `int64` / `ptr<T>` values are passed in single 64-bit Win64 GPRs (`RCX, RDX, R8, R9 -> RAX`). Changing the ABI to pass hidden fat-pointer pairs for every `int64` would break Win32 IAT calls, `atomic_add64`, `stdlib/*.ydv`, and 3-stage bootstrap.
- **Implemented Solution (`ProvPtr` in `stdlib/memory.ydv`):**
  - `ProvPtr` is a first-class Qadav `record` carrying `(addr, base, size, gen, slot_idx, slots, gen_tbl, magic)`.
  - Preserves provenance across:
    1. Local variable assignments (`ProvPtr alias = p;`)
    2. Function parameters and returns (`step_offset(p, d) -> ProvPtr`)
    3. Pointer arithmetic (`mem_ptr_offset(p, delta)`)
    4. Record fields (`Holder { ptr_field = ... }`)
    5. Arrays (`array<ProvPtr>`)
    6. Nested function calls & register allocation
  - Freeing `p` immediately causes `alias`, `h.ptr_field`, and `arr[1]` to trap UAF (`-3`) or stale-generation (`-7`).

## 2. Cases Where Provenance Is Lost (Honest Disclosure)

- Extracting raw `p.addr` into a plain `int64` and using raw `pe_get_byte`/`pe_set_*` drops `ProvPtr` provenance.
- **Performance Trade-off Observed:** Because `ProvPtr` is a heap-allocated `record` (`VirtualAlloc` per `record_init`), calling `mem_ptr_offset` 50,000 times in a tight loop commits 4 KB per `ProvPtr` (~207.6 MB peak working set in `bench_m121_overhead.ps1`). Tight inner loops should hoist `ProvPtr` or use `SafeBuffer`/`MemTracker` base pointers.
