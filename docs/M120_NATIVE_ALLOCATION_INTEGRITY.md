# M120 — Native Allocation Metadata & Integrity (`MemTracker` & `SafeBuffer` Hardening)

**Date:** 2026-12-04  
**Milestone:** M120 (Phase 1)  
**File:** [memory.ydv](file:///c:/Users/avnis/Downloads/Qadav/stdlib/memory.ydv)

## 1. Implemented Architecture

1. **`MemTracker` Out-of-Band Metadata Registry (`stdlib/memory.ydv`):**
   - 48-byte slot entries (`user_ptr`, `raw_base`, `size_bytes`, `alignment`, `state` [`1=LIVE`, `2=FREED`], `magic_tag = (user_ptr ^ size_bytes) ^ 1363231821`).
   - `16B` front (`0xA5`) and `16B` tail (`0x5A`) redzone canaries around each `VirtualAlloc` payload.
   - Power-of-2 alignment validation (`8..4096`), integer-overflow checks (`size_bytes <= 0` or `> 4611686018427387904` or `total < size_bytes`), and `atomic_cas64` spinlock protection (`_mt_lock` / `_mt_unlock`).
   - Deterministic trap codes & counters:
     - Invalid / null / interior-pointer free -> `-1` (`invalid_free_traps`)
     - Double free -> `-2` (`double_free_traps`)
     - Use-after-free (`mem_check_access`) -> `-3` (`uaf_traps`)
     - Metadata tag corruption -> `-4` (`corrupt_traps`)
     - Redzone canary corruption on free -> `-5` (`redzone_traps`)
     - Out-of-bounds access (`mem_check_access`) -> `-6` (`oob_traps`)
2. **`SafeBuffer` & `mem_alloc_bytes` Hardening (`stdlib/memory.ydv`):**
   - `mem_alloc_bytes` rejects `size_bytes <= 0` or `> 9223372036854775792`.
   - `sbuf_new` checks `cap` overflow and writes a 16-byte tail canary (`0x5A`); `sbuf_free` verifies the tail canary before `VirtualFree` and returns `-4` if corrupted.

## 2. Limitations

- `mem_alloc_bytes` / `mem_free_bytes` remain un-tracked for zero-overhead raw allocation; callers requiring tracked metadata use `MemTracker` or `SafeBuffer` / `QRegion` / `AutoHeap`.
- Raw pointer dereferences outside `MemTracker` / `SafeBuffer` / `AutoHeap` / `--mem-debug` are not universally shadow-checked (see `docs/M120_MEMORY_SAFETY_INSTRUMENTATION.md`).
