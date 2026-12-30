# QADAV LIMITATIONS AND OPEN PROBLEMS

1. **No NVIDIA CUDA Hardware on Host (`M124.14 PARTIAL`):** `nvidia-smi=False` (`cuda=0` in `gpu_probe_caps`); Vulkan `1.3.215` and AVX2 (`O0=5593 ms` vs `O2=15 ms`, identical `CHK=16785408`) are verified, while CUDA kernel execution remains untested on this host.
2. **Classical Quantum Simulation Only (`M124.14 PARTIAL`):** `is_hardware_qpu=0`; MPS (`5/5`) and Vulkan compute are classical simulations, not physical QPU hardware.
3. **macOS Debugger SIP Restriction (`M124.10 PARTIAL`):** Restricted to `PT_TRACE_ME + PT_CONTINUE`; `PTRACE_GETREGS`/`PEEKDATA`/`task_for_pid` are unavailable under macOS SIP without entitlements.
4. **Legal Patent Status (`M124.13`):** All 25 innovations now have distinct, independently tested technical implementations (`PATENTS_25_FULL_PASS=25/25`, `M124_13_DISTINCT_ALGOS_PASS=11/11`); legal patentability and patent grants remain outside repository scope.
5. **Web & Database Scope:** `db_native.ydv` is a bounded fixed-schema transactional key-row store (max 256 rows), not a full SQL RDBMS; SQLite/PostgreSQL/MySQL wire clients, HTTP/2, and WebSocket server loops are not yet implemented.
6. **PyTorch Comparison Absent on Host:** `No module named 'torch'` in host Python `3.15.0`; AI comparison is against matched pure Python (not PyTorch).
7. **Final Certification (`M124.15 PARTIAL`):** Held `PARTIAL` until `M124.10` (macOS SIP) and `M124.14` (CUDA/QPU hardware) close all mandatory criteria.
