# M110 GC Root Safety Report

- **GC Classification (Explicit Honest Scope):** `AutoHeap` (`stdlib/automem.ydv`) implements **explicit-root, explicitly-linked hybrid RC + BFS mark-and-sweep cyclic GC** (`am_link`, `am_unlink`, `am_gc_collect`), NOT compiler-automatic stack-map tracing.
- **Root & Metadata Hardening (`M110-E`):**
  - `n_roots < 0` -> `-2`; `n_roots > 0 && roots_buf == 0` -> `-3`; `n_roots > max_slots` -> `-4`; corrupted/null `slot_table`/`edge_table`/bounds -> `-5`.
  - Invalid or already-released root handles increment `h.uaf_traps` and are skipped safely without dereferencing unmapped memory.
- **Verification (`scripts/test_m110_dll_gc_ckpt_avx2.ps1` + `M109-D`):**
  - `GC_ROOT_SAFETY_OK traps=2` (self-cycle `A->A`, duplicate links, released root, invalid root, invalid unlink).
  - `GC_CYCLIC c2=2 c3=3 kept=0 shared_rec=2 stress500_rec=1000 live=0`.
