# M105 Ablation and Failure Report

**Date:** 2026-12-03

---

## 1. Negative & Rejected Experiments (Preserved for Scientific Integrity)

### A. Rejected After Experiment: #24 Self-Optimizing Online Micro-Probe Scheduler
- **Hypothesis:** Running a short runtime micro-probe (`sched_online_probe_dispatch`) between fused and unfused kernels would adaptively pick the faster kernel on unknown hardware.
- **Ablation Result (`test_m105_innovations.ps1` TEST 5):**
  - `online_ms = 16 ms` (`20,000`-iter probe + `10,000` calls)
  - `static_ms = 15 ms` (`10,000` calls directly using static `ai_fused_linear_relu_into`)
- **Root Cause of Failure:**
  1. On Windows x64, `GetTickCount64()` has `15.6 ms` timer resolution, making short probes (`<15 ms`) noisy and indistinguishable.
  2. Probing both kernels wastes ~`2x` the probe budget before real work begins, resulting in `+1 ms` (`+6.7%`) net slowdown with zero accuracy or throughput benefit over `#3` (static cost model) + `#4` (deterministic dispatch).
- **Decision:** **Rejected after experiment.** Do not enable online micro-probing in default runtime paths.

### B. Negative Crossover Finding: #10 Cache-Blocked Tiled MatMul on $32 \times 32$
- **Ablation Result (`test_m105_innovations.ps1` TEST 2):**
  - `tiled32_ms = 31 ms` vs `naive32_ms = 16 ms` (`20` iterations of $32 \times 32$, `tile_b = 8`).
- **Root Cause:** $32 \times 32 \times 8\text{ B} = 8\text{ KB}$ per matrix (`24 KB` total), which fits completely inside a standard `32 KB` L1 data cache. Thus the 6-nested-loop tiling index arithmetic (`r0, c0, k0, r, c, k`) adds pure instruction overhead without reducing cache misses.
- **Decision:** Advance `ai_tiled_matmul_into` ONLY for matrices exceeding L1/L2 cache (`>= 128 x 128`), and dispatch to `tensor2d_matmul_into` for smaller matrices.

### C. Negative PCO Witness Verification (#2)
- **Ablation (`test_m105_innovations.ps1` TEST 1):** When an external `RET` / read of intermediate `d1` is inserted at `i+3`, `ir_pco_verify_fuse` returns `0` and `ir_ai_fuse` refuses to fuse (`0` fused), preventing silent miscompilation.

### D. Blocked Hardware Dependency: #20 Quantum-Classical Resource Optimization
- **Status:** **Blocked** for actual QPU execution (no physical quantum processor attached on Windows x64 CPU-only host). Classical stabilizer/statevector boundary estimation is handled by `#18` (`hcq_boundary_check`).
