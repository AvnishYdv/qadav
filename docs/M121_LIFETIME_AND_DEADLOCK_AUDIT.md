# M121-E — Deadlock, Lifetime & Resource Integrity Audit

**Date:** 2026-12-05  
**Suite:** [test_m121_lifetime.ps1](file:///c:/Users/avnis/Downloads/Qadav/scripts/test_m121_lifetime.ps1) (`2/2 PASS`, bounded `15,000 ms` process timeout)

## 1. Audited Failure Modes

- **Deadlock / Lock Recursion:** `_am_lock` and `_mt_lock` are non-reentrant `atomic_cas64` spinlocks with bounded `10,000,000` spins (`cpu_pause`). Audited all internal helpers (`_am_reclaim_slot`, `_am_clear_edges`, `mem_ptr_free` -> `mem_free_tracked`) to ensure no nested lock acquisition occurs on the same lock.
- **Double Destruction:** `mem_tracker_destroy(t)` and `am_heap_free(h)` are idempotent (`slots == 0`, `slot_table == 0`); `region_destroy(r)` returns `-2` cleanly.
- **OOM / Failed Allocation Cleanup:** `am_alloc` OOM rejection (`oom_rejects++`) preserves `live_bytes` and `live_allocs` invariants (`LIFE_01` verified).
- **Thread Timeout / Cleanup:** `LIFE_02` verified bounded `WaitForSingleObject(h, 1)` returning `258` (`WAIT_TIMEOUT`) followed by clean join and `CloseHandle(h)`.

## 2. Remaining Risks

- Calling `chan_destroy(ch)` twice on the same raw `int64` pointer after `VirtualFree` unmaps `ch` would read unmapped memory (OS access violation), because `chan_destroy` takes a raw `int64` rather than an out-of-band handle.
- `am_gc_collect` assumes caller-supplied `roots_buf` is quiescent (no automatic OS thread stack scanning).
