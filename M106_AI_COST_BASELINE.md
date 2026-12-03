# M106 AI Cost Baseline — Profiling & Bottleneck Audit

**Date:** 2026-12-03  
**Host Target:** Windows 10/11 x64, CPU-first, `8 GB` RAM, zero external AI runtimes (`llama.cpp`/GGUF/Python/LLVM not required).  
**Compiler:** `bin/qyn_native.exe` (`SHA256=CE40DAE19823A995D27AC772EF9C84A221D5184A94EC65D4B1B4FC6F322593DC`, `1,055,232 B`).

---

## 1. Profiled Baseline Measurements (Live Execution)
| Workload | Parameters / Size | Measured Runtime | Storage / Binary | Identified Bottleneck |
|---|---:|---:|---:|---|
| `NativeMLP(16, 32, 4)` (`200` SGD steps) | `676` `float64` | `16 ms` train, `0 ms` ckpt | `40,960 B` EXE, `5,448 B` ckpt (`8 B/param`) | Unquantized `float64` weights (`8x` larger than INT8); per-layer separate allocations |
| `QnmfV4Fabric(D=32, S=8)` (`1,000` store+recall) | `8,192` `float64` | `62 ms` (`62 us`/cycle) | `65,536 B` slot matrices (`8 B/param`) | Dense `float64` slot matrices scale as $8 S D^2$ bytes |
| `scripts/benchmark_qnmf_vs_transformer.ps1` | $D=64$, $N \in [64..2048]$ | — | Transformer $O(N^2 + Nd)$ vs QNMF $O(d^2 + Nd)$ | QNMF already achieves $O(N)$ sequence memory vs Transformer $O(N^2)$, but lacks INT8 slot compression |
| Multi-Process Distributed AI | Single-process only | — | `stdlib/dist_sched.ydv` | No independent OS process IPC / WinSock2 worker-coordinator AI execution verified yet |

## 2. M106 Engineering Targets
1. **Native Inference Engine (`stdlib/inference_engine.ydv`):** Arena-backed single-slab model graph, INT8 Q8 quantized fused inference (`8x` weight storage reduction), sparse zero-skipping inference, adaptive confidence early-exit, and memory-aware gradient accumulation + QAT trade-off evaluation.
2. **QNMF Low-Cost (`stdlib/qnmf_lowcost.ydv`):** `QnmfCompactQ8` storing slot matrices as signed INT8 (`1 byte/entry` + per-slot scale), sparse top-1 slot activation, and 5-seed quality-per-byte evaluation.
3. **Hardware-Neutral Quantum-Inspired Interface (`stdlib/quantum_neutral.ydv`):** Unified `QNeutralCircuit` interface dispatching Clifford tableau / low-rank MPS / classical statevector simulation with explicit `is_hardware_qpu = 0`.
4. **Multi-Process Distributed AI (`stdlib/cluster_ai.ydv` + `tools/m106_worker.ydv`):** Real independent OS processes communicating over WinSock2 `127.0.0.1` TCP for distributed inference/gradient aggregation and crash recovery.
