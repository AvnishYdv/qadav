# M104 Experimental Evidence & Reproducibility Log

**Date:** 2026-12-03  
**Bootstrap Hash:** `15B340CBE0116378A363C1B954D46AAAD14713FD26D67DD88EE8C945B6EF98E4` (`Stage1==Stage2==Stage3`, `1,055,232` bytes)

---

## 1. M104 Test Suite (`scripts/test_m104_ai_native_and_qnmf.ps1`) — `5/5 PASS`

| Test | Command / Target | Measured Output | Status |
|---|---|---|---|
| **TEST 1: AI-IR Opcodes & Fusion** | `t1_ai_ir.ydv` | `AI_IR_FUSE act=4->2 cost=23->19`; negative `ir_verify` `rc=2` | **PASS** (`exit=42`) |
| **TEST 2: AI Execution Runtime** | `t2_ai_rt.ydv` | Fused vs Unfused bit-identical (`diff <= 1e-6`), INT8 Q8 error `<= 0.25`, Sparse MatMul `sk >= 2`, `AI_IR_BENCH_5K fused_ms=0 unfused_ms=0` | **PASS** (`exit=42`) |
| **TEST 3: QNMF-v4 5-Seed Continual Learning** | `t3_qnmf_v4.ydv` | Seeds `42, 123, 999, 2026, 7777`: each `RetA=4/4`, `UnchainedFP=0/4` (`20/20` total retention, `0/20` FP) | **PASS** (`exit=42`) |
| **TEST 4: Native MLP Train & Checkpoint** | `t4_nn_native.ydv` | `NN_TRAIN train_ms=32 heldout_acc=4/4`; checkpoint save/load + tamper rejection verified | **PASS** (`exit=42`) |
| **TEST 5: AGI Compositional Planner** | `t5_agi_plan.ydv` | `AGI_PLAN 0->3_hops=3 0->6_abstain=-1` | **PASS** (`exit=42`) |

## 2. Full Regression Matrix
Executed in this session (results recorded after final compiler/stdlib edits):
- `scripts/bootstrap.ps1`: `Stage1==Stage2==Stage3=True` (`15B340CB...`) — **PASS**
- `scripts/test_m104_ai_native_and_qnmf.ps1`: `passed=5 failed=0` — **PASS**
- Full 23-suite regression sweep (`test_m104`..`test_m88`, `test_p17`, 4 QNMF suites): `TOTAL=23/23 FAILED_SUITES=0` — **PASS** (`task-75913`)
