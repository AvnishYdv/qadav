# Qadav Permanent Innovation Research Backlog

**Updated:** 2026-12-03 (Post-M105)

| Priority | Innovation / Area | Current Status | Next Concrete Research Action |
|---:|---|---|---|
| P1 | **#5 Unified Scalar-Tensor Execution** | Research only | Design polyhedral loop-nest lowering unifying scalar `cycle` loops with `T_MATMUL`/`T_ADD` IR opcodes |
| P1 | **#9 Lifetime-Aware Computation** | Research only | Connect frontend borrow-end points (`code=19` liveness) to `IRModule` in-place buffer reuse |
| P2 | **#1 Computational Intent Compiler** | Prototype | Add `intent(exact|q8|sparse)` syntax attribute in `qyn_native.ydv` parser |
| P2 | **#7 Associative Persistent Memory** | Implemented, partially verified | Benchmark disk-backed QNMF slot persistence at `10,000+` slots on `8 GB` RAM |
| P2 | **#18 Hybrid Classical-Quantum IR** | Prototype | Lower `hcq_boundary_check` directly to `internal/qadav_native/quantum.ydv` stabilizer vs statevector dispatch |
| P3 | **#25 Unified Learning-Compute-Memory Architecture** | Research only | Co-optimize `NativeMLP`/`QNMFv4` gradient updates, `ArenaPlan` layout, and `ir_ai_fuse` in one pass |
| Blocked | **#20 Quantum-Classical Resource Optimization** | Blocked | Awaiting real QPU hardware/simulator telemetry outside Windows CPU-only host |
| Closed | **#24 Self-Optimizing Execution Scheduler** | Rejected after experiment | Closed: `+6.7%` probe overhead (`16 ms` vs `15 ms`); use static `#3` + `#4` instead |
