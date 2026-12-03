# M106 Comparative Benchmarks — Cost, Quality, Memory & Scaling

**Date:** 2026-12-03  
**Test Suite:** [test_m106_low_cost_ai.ps1](file:///c:/Users/avnis/Downloads/Qadav/scripts/test_m106_low_cost_ai.ps1)

---

## 1. Multi-Seed Cost & Quality Comparison (5 Seeds: `42, 123, 999, 2026, 7777`)

| Architecture / Mode | Model Size (Bytes) | Accuracy / Retention (5 Seeds) | Mean / Median / Variation | Efficiency Gain |
|---|---|---|---|---|
| `NativeMLP(2,4,1)` (`float64`) | `176 B` ckpt (`8 B/param`) | `5/5` per seed (`25/25`) | `5.0 / 5.0 / 0.0` | Baseline |
| `LowCostQ8MLP(2,4,1)` (`INT8 Q8`) | `28 B` ckpt (`1 B/param`) | `5/5` per seed (`25/25`) | `5.0 / 5.0 / 0.0` | **`6.29x` smaller ckpt** (`8x` weight RAM) |
| `QnmfV4Fabric` ($D=16, S=8$, `float64`) | `16,384 B` slots | `4/4` per seed (`20/20`) | `4.0 / 4.0 / 0.0` | Baseline QNMF |
| `QnmfCompactQ8` ($D=16, S=8$, `INT8 Q8`) | `2,048 B` slots | `4/4` per seed (`20/20`) | `4.0 / 4.0 / 0.0` | **`8.00x` smaller slot RAM** |
| Local QA App (`QnmfCompactQ8`, $D=8, S=4$) | `256 B` slots | `4/4` hits, `0/2` false hits | Peak RAM `2,532 KB` (`2.47 MB`) | Fits `>3,000x` inside `8 GB` RAM |

## 2. Quantum-Inspired & Distributed Measurements
- **`QNeutralCircuit`:** Clifford `512` qubits = `1,049,600 B` (`1.00 MB`); Statevector `16` qubits = `1,048,576 B` (`1.00 MB`); MPS `40` qubits ($\chi=4$) = `5,120 B` (`5.0 KB` vs `16 TB` full statevector).
- **2-Process TCP Distributed Inference:** `32` bytes wire payload, `rtt_ms=0`, `coord=42`, `worker=0`.
