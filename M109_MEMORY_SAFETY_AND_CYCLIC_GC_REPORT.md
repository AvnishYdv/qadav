# M109 Memory Safety & General-Purpose Cyclic GC Report

- **Implementation (`stdlib/automem.ydv`):**
  - Added directed reference graph tracking (`edge_table`, `edge_cnt`, `max_edges=16384`) with `am_link(h, src, dst)` and `am_unlink(h, src, dst)`.
  - Implemented general-purpose reachability mark-and-sweep collector `am_gc_collect(h, roots_buf, n_roots)` using BFS from explicit root handles, reclaiming all unreachable nodes and arbitrary cycles (`_am_reclaim_slot` + `VirtualFree`) and clearing dead edges.
- **Verification (`scripts/test_m109_selfhost_gc_qnmf.ps1`):**
  - 2-node unreachable cycle (`A <-> B`): reclaimed `2`, `live_allocs=0`.
  - 3-node unreachable cycle (`C -> D -> E -> C`): reclaimed `3`, `live_allocs=0`.
  - Reachable cycle (`R -> P <-> Q`) with root `[R]`: preserved (`0` reclaimed, `live=3`), then reclaimed (`3`, `live=0`) after dropping `R`.
  - Shared reference (`root -> S`, `d1 <-> d2 -> S`): reclaimed `2` (`d1, d2`), preserved `2` (`root, S`).
  - 500-cycle leak stress test: `1000` reclaimed, `live=0`, `live_bytes=0`.
