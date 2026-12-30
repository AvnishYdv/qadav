# QADAV LIMITATIONS AND REMAINING GAPS

1. **No NVIDIA CUDA Hardware on Host (`M124.14`):** `nvidia-smi=False` (`cuda=0` in `gpu_probe_caps`); Vulkan `1.3.215` (`Intel(R) HD Graphics 520`) and CPU AVX2 are verified, while CUDA execution remains untested on this host.
2. **Quantum Simulation Only (`M124.14 PARTIAL`):** `is_hardware_qpu=0`; MPS (`5/5`) and Vulkan compute are classical simulations, not physical QPU hardware.
3. **macOS Debugger (`M124.10 PARTIAL`):** Restricted to `PT_TRACE_ME + PT_CONTINUE` by macOS SIP/entitlements (`PTRACE_GETREGS`/`PEEKDATA`/`task_for_pid` unavailable without SIP bypass).
4. **25 Innovations (`M124.13 PARTIAL`):** 14 dedicated algorithms + 11 shared-SHA3-256 prototypes; legal patent filing/grant status is outside repository scope.
5. **Web & Database Scope:** `db_native.ydv` is a bounded fixed-schema transactional key-row store (max 256 rows), **not** a full SQL RDBMS; full SQLite/PostgreSQL/MySQL wire clients, HTTP/2, and WebSocket servers are not yet implemented in `stdlib/`.
6. **QNMF Scale:** QNMF-v8 is verified on small-scale native workloads (`d_model=12..16`, `vocab <= 32`), not billion-parameter pretrained LLM corpora.
7. **Final Milestone (`M124.15 PARTIAL`):** Kept `PARTIAL` until `M124.10`, `M124.13`, and `M124.14` close all mandatory criteria.
