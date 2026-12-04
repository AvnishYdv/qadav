# QADAV M116 — PHASE 0D RUNTIME, MEMORY SAFETY & CONCURRENCY REPORT

**Baseline Commit:** `62efc8691d6008794e8e48296e8a39bbf07a733f` (M116 Phase 0C)  
**Compiler Binary (`bin/qyn_native.exe`):** `SHA256=99F36A5A1189822ECBFDA6F3320FC35CBB85886D1BE9C073D1FD43D67F00BE36` (`--ir-backend`)

---

## 1. 5-Subagent Ownership & Integration Summary

1. **Agent A — Allocator & Arena** (`stdlib/memory_ai.ydv`, `docs/M116_PHASE0D_ALLOCATOR_ARENA_AUDIT.md`):
   - Added `INT64_MAX - 15` overflow guards in `mem_align16`, multiplication overflow guards in `mem_plan_arena_bytes`, `VirtualAlloc` failure propagation (`alloc_cnt = -1`) in `mem_arena_new`, OOM/overflow guards in `mem_arena_alloc_f64`, double-free (`-1`) & `VirtualFree` failure (`-2`) checks in `mem_arena_free`, and null-header/data guards in `_mem_alloc_f64_arr`.
2. **Agent B — GC & Object Lifetime** (`stdlib/automem.ydv`):
   - Fixed `am_alloc` signed `int64` overflow (`nbytes > max_bytes - live_bytes`) and slot leak on `VirtualAlloc` failure.
   - Fixed `off + 8` signed overflow in `am_write_u64`/`am_read_u64`, added `_am_clear_edges` on `am_release`/`_am_reclaim_slot` to prevent stale-edge retention on slot reuse, added `am_heap_free`, `am_gc_collect` BFS queue bounds, and `slot_table`/`edge_table` null guards.
3. **Agent C — Safe Memory** (`stdlib/memory.ydv`):
   - Fixed `QRegion` (`region_new`, `region_alloc`) `INT64_MAX - 15` alignment overflow, `region_reset` null/freed check (`-1`), `region_destroy` double-destroy (`-2`) & `VirtualFree` failure (`-3`).
   - Fixed `SafeBuffer` (`sbuf_new`, `sbuf_transfer` returning `freed = -1` on `VirtualAlloc`/invalid failure, `sbuf_get_byte`/`sbuf_set_byte` UAF/OOB `-1`, `sbuf_free` `-2` double-free), plus `mem_zero`/`mem_copy` pointer-wrap and overlap-safe backward copy.
4. **Agent D — Threads & Atomics** (`stdlib/concurrency.ydv`):
   - Fixed `chan_create` (`capacity <= 0` or `> 67108864` or `qadav_alloc == 0` returning `0`), added `chan_destroy` (`VirtualFree`), made `chan_close` atomic (`atomic_cas64`), added `out_val_ptr == 0` & `cap <= 0` guards in `chan_send`/`chan_recv`, added null-pointer guards and `Sleep(0)` backoff in `spin_lock`/`spin_unlock` (`atomic_cas64`).
5. **Agent E — Security QA & Integration** (`scripts/test_m116_phase0d.ps1`):
   - Note: Agent E subagent hit `RESOURCE_EXHAUSTED (429)` during execution; the orchestrator completed `scripts/test_m116_phase0d.ps1` and the 12 runtime/memory/concurrency regression suites directly.

---

## 2. Real Ownership, GC & OS Dependency Semantics (No Overclaiming)

- **`AutoHeap` (`stdlib/automem.ydv`):** Hybrid **manual reference counting** (`am_retain`/`am_release`) plus **explicit-root tracing mark-and-sweep** (`am_gc_collect(h, roots_buf, n_roots)`) over edges explicitly registered via `am_link`/`am_unlink`. There is **no** automatic stack scanning or implicit write barrier.
- **`QRegion` & `SafeBuffer` (`stdlib/memory.ydv`):** Explicit region/buffer handles (`region_destroy`, `sbuf_free`, `sbuf_transfer`); safety traps return negative error codes (`-1` UAF/OOB/invalid, `-2` double-free, `-3` `VirtualFree` failure).
- **OS Dependencies (`KERNEL32.dll`):** `VirtualAlloc`, `VirtualFree`, `CreateThread`, `WaitForSingleObject`, `GetExitCodeThread`, `CloseHandle`, `Sleep`. Hardware/atomic primitives (`atomic_add64`, `atomic_cas64`, `cpu_pause`) lower directly to x86-64 `LOCK XADD`, `LOCK CMPXCHG`, `PAUSE`.
- **Race-Detection Limits:** Windows host has no ThreadSanitizer (TSan) for Qadav native PE32+ binaries; passing 4-worker contention stress (`add=20000`, `cas=20000`) demonstrates correctness on those runs and does not constitute a formal proof of race freedom across all schedules.

---

## 3. Verification Results

- **`scripts/test_m116_phase0d.ps1`:** **6 passed, 0 failed** (`P0D_01_Allocator_Arena_Alignment_Overflow_Failure`, `P0D_02_SafeBuffer_UAF_DoubleFree_OOB_Transfer`, `P0D_03_AutoHeap_GC_Cycles_Roots_Overflow_SeededStress` `seed=116042 live=0`, `P0D_04a_Threads_Atomics_Contention` `add=20000 cas=20000`, `P0D_04b_Bounded_Timeout_Handling` `timeout=258`, `P0D_05_Stdlib_Concurrency_Direct`).
- **Existing Runtime/Memory/Concurrency Regression (12/12 PASS):** `test_arena_safety.ps1`, `test_memory_lifetime_safety.ps1`, `test_native_concurrency.ps1`, `test_lockfree_mpmc_stress.ps1`, `test_m102_runtime_and_stdlib.ps1`, `test_m107_completion.ps1`, `test_m108_advancements.ps1`, `test_m109_selfhost_gc_qnmf.ps1`, `test_m110_dll_gc_ckpt_avx2.ps1`, `test_m115_v1_release_audit.ps1`, `test_m116_phase0a.ps1`, `test_m116_phase0c.ps1`.

---

## 4. Acceptance Scorecard & Known Limitations

- **Software-Solvable Runtime Gates:** **19 / 20 = 95.00% IMPLEMENTED AND VERIFIED** (allocator alignment/overflow/failure propagation, `QRegion` reset/destroy, `ArenaPlan`, `SafeBuffer` bounds/UAF/double-free/transfer, `AutoHeap` explicit-root traversal, cycle reclamation, stale-edge cleanup, `CreateThread`/join/exit, `atomic_add64`/`atomic_cas64` contention, `WaitForSingleObject` timeout, `Channel_i64` & `SpinLock` lifecycle).
- **Partial (1 / 20 = 5.00%):** Combined single-binary `CreateThread` with 2 distinct worker functions (`worker_add` + `slow_worker` using `Sleep` + `atomic_cas64`) crashed with `0xC0000005` when tested together (`P0D_04a` and `P0D_04b` pass independently); requires further multi-worker `fn_addr`/register-allocation investigation. Also `stdlib/concurrency.ydv` retains `process main()` for direct standalone test runners.
- **Hardware-Blocked (Separate):** Linux `futex`/POSIX `pthreads` (`WSL_RC=50`) and macOS Mach-O threading (no Apple host).
