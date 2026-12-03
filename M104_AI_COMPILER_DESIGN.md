# M104 AI Compiler Design — IR Opcodes, Operator Fusion & F64 Codegen

**Date:** 2026-12-03  
**Files:** `compiler/qyn_ir.ydv`, `compiler/qyn_native.ydv`, `compiler/qyn_regalloc.ydv`, `docs/AI_NATIVE_IR_SPEC.md`

---

## 1. AI-Native IR Opcodes (`compiler/qyn_ir.ydv`)
| Opcode | Name | Signature | Static Cost | Semantics |
|---:|---|---|---:|---|
| `25` | `T_MATMUL` | `(PTR dst, PTR a, PTR b)` | `16` | 2D matrix multiplication |
| `26` | `T_ADD` | `(PTR dst, PTR a, PTR b)` | `4` | Elementwise tensor/bias addition |
| `27` | `T_RELU` | `(PTR dst, PTR a)` | `2` | Elementwise $\max(0, x)$ |
| `28` | `T_FUSED_LINEAR_RELU` | `(PTR dst, PTR a, PTR b)` | `18` | Single-pass fused `T_MATMUL + T_ADD + T_RELU` |

## 2. Verification & Fusion Pass
- **`ir_verify(IRModule)`:** Validates that opcodes `25..28` have `PTR` (`ty=3`) `dst`, `s1`, and (for binary ops `25, 26, 28`) `s2`. Verified negative case (`s1` = `I64`) returns `rc=2`.
- **`ir_ai_fuse(IRModule)`:** Scans active instructions for adjacent `T_MATMUL(t1, A, B) -> T_ADD(t2, t1, bias) -> T_RELU(out, t2)` chains (where `t1`, `t2` are single-use intermediates), rewrites them to `T_FUSED_LINEAR_RELU(out, A, B)`, and marks the dead `T_ADD`/`T_RELU` instructions inactive (`op=0`).
- **Measured Effect (`M104 TEST 1`):** Active instructions `4 -> 2`, static IR cost `23 -> 19`.

## 3. Native `F2I` Lowering & Spilled-`F64` `MOV` Codegen Fix
1. **`F2I` (`op=24`) in `compiler/qyn_native.ydv`:** Added automatic `CVTTSD2SI` emission when assigning a `float64` expression to an `int64` variable or parameter.
2. **Spilled-`F64` `MOV` Bug Fix in `compiler/qyn_regalloc.ydv`:**
   - **Root Cause:** In `op=2` (`MOV`) for `F64` (`ty == 2`), the self-move elimination guard checked `r_dst_m < 100 || r_dst_m != r_s1_m`. When both `dst` and `s1` were spilled (`r_dst_m == 999999`, `r_s1_m == 999999`), the condition evaluated to `false`, silently dropping the stack-to-stack `MOV` and leaving loop-local `float64` variables at `0.0`.
   - **Fix:** Updated guard to `r_dst_m < 100 || r_dst_m > 103 || r_dst_m != r_s1_m` so spilled `F64` moves always emit `movsd xmm0, [rbp+s1]; movsd [rbp+dst], xmm0`.
   - **Verification:** Re-bootstrapped (`Stage1==Stage2==Stage3`, `15B340CB...`), unblocking all multi-array `float64` kernels (`ai_fused_linear_relu_into`, `qnmf_v4`, `nn_native`).
