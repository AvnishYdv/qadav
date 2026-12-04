# M120 — Phase 0 Baseline Forensic Audit

**Date:** 2026-12-04  
**Starting Commit:** `07c5ae00e92abe34821c29ecd72bd625981c4af5` (`main`)  
**Compiler:** `bin/qyn_native.exe` (`SHA256=AECA1599BF0E6270C1583EB4B19E12A78DD92E1A8A7DEFCE4A60BEDC7D0816EF`, `1,190,912` bytes, `[IR-BACKEND] fns=250`)

## 1. Pre-Edit Test Reproduction

- `scripts/test_m116_phase0d.ps1`: `7 passed, 0 failed` (`P0D_RC=0`)
- `scripts/test_memory_lifetime_safety.ps1`: `PASSED` (`MLS_RC=0`)
- `scripts/test_arena_safety.ps1`: `PASS` (`ARENA_RC=0`)

## 2. Actual Implementation Audit (Before M120 Changes)

1. **`stdlib/memory.ydv`:**
   - `mem_alloc_bytes(size_bytes)` / `mem_free_bytes(ptr)` call `VirtualAlloc` / `VirtualFree` directly with **zero** allocation metadata, **zero** alignment/overflow guard, **zero** double-free or invalid/interior-pointer free detection, and **zero** canary/redzone protection.
   - `QRegion` tracks `base_ptr`, `capacity`, `offset`, `peak_used`, `alloc_count`, `reset_count`, `is_freed` (`region_alloc` aligns to 16B and checks integer overflow), **but** has no metadata magic/integrity guard and no concurrency synchronization.
   - `SafeBuffer` tracks `ptr`, `cap`, `magic=1363301702`, `freed` (`0=live, 1=freed, 2=moved`), checks `idx < 0 || idx >= b.cap` in `sbuf_get_byte`/`sbuf_set_byte`, **but** lacks overflow guard on `cap` in `sbuf_new` and lacks payload canary/redzone detection for raw pointer writes.
2. **`stdlib/automem.ydv` (`AutoHeap`):**
   - Tracks 32B out-of-band slot descriptors (`payload_ptr, refcnt, size_bytes, state`) and 16B edge descriptors, with `VirtualFree` on reclaim and mark-and-sweep `am_gc_collect`.
   - **Concurrency & integrity gaps:** `AutoHeap` has **no** lock/atomic synchronization on `slot_table`, `edge_table`, `live_bytes`, or `next_slot` (unsafe under concurrent `CreateThread` workers), and `slot_table` has no magic/integrity check.
3. **`stdlib/concurrency.ydv`:**
   - `chan_create` / `chan_send` / `chan_recv` / `chan_close` use hardware `atomic_add64` (`lock xadd`) and `atomic_cas64` (`lock cmpxchg`) + `cpu_pause`.
   - **Concurrency gap:** `chan_destroy` calls `VirtualFree(ch, 0, 32768)` immediately without marking a destroyed/magic state or draining active threads, risking UAF if a thread is mid-`chan_send`/`chan_recv`.
4. **Compiler (`compiler/qyn_native.ydv`, `compiler/qyn_regalloc.ydv`):**
   - `--ir-backend` emits inline array bounds checks (`L8054-8071`) calling the bounds trap stub (exit code `99`) and imports real `VirtualFree` (`iat_slot=12`).
   - Note: legacy emitter (`L1916`) still stubs `VirtualFree` as `xor eax, eax; ret` (`0`), whereas `--ir-backend` (default) uses real Win32 `VirtualFree`.
   - **Missing:** No Qadav-native diagnostic/instrumented build mode (`--mem-debug` / `--safety-check`) or native allocation metadata registry for raw allocations.
