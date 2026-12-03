# M104 AI-Native Baseline Inspection

**Date:** 2026-12-03  
**Git HEAD:** `a1e278819dfda01561f8cc62ee13ffda64a705be` (M103 verified)  
**Verified Compiler (`bin/qyn_native.exe`):** `SHA256 = 00889E3793568B5FC49A7A6065100A1FF33720578B0C2627EEC11743B0B70839` (`1,055,232` bytes)

## 1. Compiler, IR & Native Backend Reality
- **`compiler/qyn_ir.ydv`:** Supports scalar/memory/control opcodes `0..24` (`I64`, `F64`, `PTR`, `BOOL`, `I2F`, `F2I`), `ir_verify`, `ir_op_cost`/`ir_static_cost`, and fixed-point `ir_optimize`. **No dedicated AI/tensor opcodes or operator fusion pass exist yet.**
- **`stdlib/tensor_ir.ydv`:** Provides `Tensor2D` (`rows`, `cols`, `array<float64> data`), `tensor2d_add_into`, and `tensor2d_matmul_into` on Unified IR + XMM2..XMM5. **No autograd, optimizers, quantization, sparse kernels, or model checkpointing on Unified IR.**

## 2. QNMF Baseline Measurements (Live Execution)
Executed `scripts/test_p13_qnmf_dynamic_slots.ps1` and `scripts/test_p14_qnmf_advanced.ps1`:
- **`D=16, N=24, S=8`:** `S1 = 18..20/24`, `DynMS = 24/24` across 5 seeds (`42, 123, 999, 2026, 7777`).
- **`D=64, N=64, S=8`:** `DynMS = 63/64` on seeds `999, 2026` (1 collision), `64/64` on `42, 123, 7777`.
- **Continual Learning (`CONT_ABC`, Task A -> B -> C):** `S1_RetA = 0..2/12`, **`DynMS_RetA = 7..11/12`** (loses 1–5 out of 12 Task-A items due to additive interference in shared slots).
- **Multi-Hop Reasoning (`REASON`):** `1Hop = 8/8`, `2Hop = 8/8`, **`Unchained = 0..2/8`** (false positives when unchained queries lack strict margin abstention).

## 3. Target Hardware & Constraints
- Windows 10/11 x64, 8 GB RAM, CPU-first, local-first, zero cloud/GPU/LLVM dependencies.
