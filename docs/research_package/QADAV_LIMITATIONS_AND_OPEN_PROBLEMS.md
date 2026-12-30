# QADAV LIMITATIONS AND OPEN PROBLEMS

1. **No NVIDIA CUDA Hardware on Host (`M124.14 PARTIAL`):** `nvidia-smi=False` (`cuda=0` in `gpu_probe_caps`); Vulkan `1.3.215` and AVX2 are verified, while CUDA kernel execution remains untested on this host.
2. **Classical Quantum Simulation Only (`M124.14 PARTIAL`):** `is_hardware_qpu=0`; MPS (`5/5`) and Vulkan compute are classical simulations, not physical QPU hardware.
3. **macOS Debugger SIP Restriction (`M124.10 PARTIAL`):** Restricted to `PT_TRACE_ME + PT_CONTINUE`; `PTRACE_GETREGS`/`PEEKDATA`/`task_for_pid` are unavailable under macOS SIP without entitlements.
4. **25 Innovations (`M124.13 PARTIAL`):** 14 dedicated algorithms + 11 shared-SHA3-256 prototypes; legal patent grants are outside repository scope.
5. **Web & Database Scope:** `db_native.ydv` is a bounded fixed-schema transactional key-row store (max 256 rows), not a full SQL RDBMS; SQLite/PostgreSQL/MySQL wire clients, HTTP/2, and WebSocket server loops are not yet implemented.
6. **PyTorch Comparison Absent on Host:** `No module named 'torch'` in host Python `3.15.0`; AI comparison is against matched pure Python.
7. **Project F Token Query Parsing:** `/predict?token=99` parsed only the leading digit `9` (`{"input_token":9,...}`).
8. **Final Certification (`M124.15 PARTIAL`):** Held `PARTIAL` until `M124.10`, `M124.13`, and `M124.14` close all mandatory criteria.
