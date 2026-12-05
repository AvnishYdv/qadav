# M121-D — Adversarial Concurrency Verification Report

**Date:** 2026-12-05  
**Suite:** [test_m121_concurrency.ps1](file:///c:/Users/avnis/Downloads/Qadav/scripts/test_m121_concurrency.ps1) (`3/3 PASS`, `0` timeouts/deadlocks)

## 1. Concurrency Audits & Fixes

- **`stdlib/automem.ydv`:** Wrapped `am_write_u64`, `am_read_u64`, `am_link`, `am_unlink`, and `am_gc_collect` in `_am_lock(h)` / `_am_unlock(h)` (`atomic_cas64` + `cpu_pause`), closing the GC-vs-alloc/free race present in M120.
- **`stdlib/concurrency.ydv`:** Verified `chan_send`/`chan_recv` `active_ops` (`ch+32`) and `magic` (`ch+40`) drain in `chan_destroy`.
- **`stdlib/memory.ydv`:** Verified `_mt_lock` / `_mt_unlock` (`atomic_cas64`) on `MemTracker`.

## 2. Executed Concurrency Tests

| Test | Threads | Iterations | Result | Accounting / Invariant |
|---|---:|---:|---|---|
| `CONC_01_MultiThread_Alloc_Release_Accounting` | 4 | 200/thread (`800` total) | `PASS (rc=0)` | `frees=800, live=0`, 0 leaks, 0 deadlocks |
| `CONC_02_AutoHeap_GC_Spinlock_Stress` | 2 + main | 20 GC cycles + 100/thread | `PASS (rc=0)` | `rec=2/cycle, live_allocs=0, live_bytes=0` |
| `CONC_03_Contention_40k_Atomics` | 4 | 10,000/thread (`40,000` each) | `PASS (rc=0)` | `add=40000, cas=40000` |

## 3. Honest TSan Limitation

- **No TSan:** LLVM ThreadSanitizer (`tsan`) runtime is unavailable on Windows x64 (`x86_64-pc-windows-msvc`). Passing stress tests demonstrates absence of observed failures under those schedules, **not** mathematical race freedom across all possible user programs.
