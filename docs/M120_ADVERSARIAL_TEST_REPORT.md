# M120 — Adversarial Test Report

**Date:** 2026-12-04  
**Suite:** [test_m120_adversarial.ps1](file:///c:/Users/avnis/Downloads/Qadav/scripts/test_m120_adversarial.ps1)  
**Result:** `PASSED=8, FAILED=0, TOTAL=8` (`RC=0`)

| Test | Defect / Invariant Covered | Expected | Actual | Exit Code | Detected? |
|---|---|---|---|---:|---|
| `ADV_01_MemTracker_All_Defects` | Heap OOB read/write, interior/null free, double free, UAF, redzone tail corruption, metadata `magic_tag` corruption, `int64` overflow, invalid alignments (`12, 4, 8192`) | All traps recorded (`invalid_free=2, double_free=1, uaf=1, redzone=1, corrupt=1, overflow=2, align=3`) | `ADV_01_MEMTRACKER_OK` | `0` | **YES** |
| `ADV_02_SafeBuffer_Canary_And_Bounds` | `SafeBuffer` OOB get/set (`-1`), raw OOB tail canary corruption (`-4`), double free (`-2`) | Trapped cleanly | `ADV_02_SAFEBUF_OK` | `0` | **YES** |
| `ADV_03_AutoHeap_GC_Roots_And_Cycles` | GC root preservation (`r`), 2-node cycle reclamation (`reclaimed=2`), post-GC UAF (`-1`), double release (`-2`) | Reclaimed cycle, kept root | `ADV_03_AUTOHEAP_GC_OK` | `0` | **YES** |
| `ADV_04_Concurrent_Alloc_Free_Contention` | 4-thread `CreateThread` x `2000` `atomic_add64` (`total=8000`) + `AutoHeap` lock lifecycle | `total=8000`, `AutoHeap` clean | `ADV_04_CONCURRENCY_OK` | `0` | **YES** |
| `ADV_04b_Concurrent_MemTracker` | Dual-thread `CreateThread` + `atomic_cas64` on `MemTracker`-tracked buffers | Clean free, no corruption | `ADV_04B_CONCURRENT_MT_OK` | `0` | **YES** |
| `ADV_05_MemDebug_NullPtr_Trap` | `--mem-debug` null pointer read `pe_get_byte(0, 0)` | Deterministic trap (`rc=99`) | Trapped (`rc=99`) | `99` | **YES** |
| `ADV_06_MemDebug_ZeroAlloc_Trap` | `--mem-debug` zero-size `qadav_alloc(0)` | Deterministic trap (`rc=99`) | Trapped (`rc=99`) | `99` | **YES** |
| `ADV_07_MemDebug_CleanProgram_OK` | Valid `MemTracker` program under `--mem-debug` | Normal execution (`rc=0`) | `ADV_07_MEMDEBUG_CLEAN_OK` | `0` | **YES** |

## Undetected Cases (Honest Disclosure)
- Uninstrumented raw pointer arithmetic (`pe_get_byte(valid_ptr, huge_oob_off)`) without `MemTracker`/`SafeBuffer` is **not** bounds-checked at the hardware/IR level (only null/negative base pointers and `array<T>` indexing are trapped by `--mem-debug` + IR backend).
- Data races on unsynchronized user memory are **not** detected at runtime (no TSan instrumentation).
