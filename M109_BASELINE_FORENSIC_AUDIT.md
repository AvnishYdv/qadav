# M109 Baseline Forensic Audit

- **Starting Commit:** `325d1a4` (M108)
- **Baseline Compiler (`bin/qyn_native.exe` at M108):** Built via legacy emitter (`24C608BC...`, `1,055,232` bytes).
- **Primary P0 Defect Identified:** `bin\qyn_native.exe compiler\qyn_native.ydv --ir-backend -I compiler -o tmp.exe` exited with `SELF_IR_RC=24` (Unified IR compatibility gate failure).
- **Secondary Gaps:**
  1. `stdlib/automem.ydv` only supported explicit pair reclamation (`am_cycle_reclaim_pair`), not general-purpose graph reachability cyclic GC.
  2. `stdlib/qnmf_lowcost.ydv` persistent checkpoint loader lacked magic check, version field, dimension/slot bounds, positive-finite scale validation, and `ReadFile`/`WriteFile` status checks; FNV-1a needed strict classification as corruption-detection checksum.
  3. Controlled AVX2 benchmark across multiple vector sizes and QNMF diverse OOD/noisy/unchained validation needed dedicated M109 gates.
  4. Linux/macOS native execution and multi-machine distributed execution were blocked on single Windows x64 host (`WSL_RC=50`).
