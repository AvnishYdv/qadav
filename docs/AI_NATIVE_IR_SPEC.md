# Qadav AI-Native Intermediate Representation (AI-IR) Specification (M104)

## 1. Design Principle
Instead of lowering neural layers into opaque function calls that hide tensor structure from the optimizer, Qadav's Typed IR (`compiler/qyn_ir.ydv`) elevates core tensor algebra into first-class typed opcodes (`25..28`):

| Opcode | Name | Operands | Static Cost $C_{\text{op}}$ | Semantics |
|---|---|---|---|---|
| `25` | `T_MATMUL` | `dst, s1(PTR), s2(PTR)` | `16` | $C = A \times B$ |
| `26` | `T_ADD` | `dst, s1(PTR), s2(PTR)` | `4` | $C = A + B$ |
| `27` | `T_RELU` | `dst, s1(PTR)` | `2` | $C = \max(0, A)$ |
| `28` | `T_FUSED_LINEAR_RELU` | `dst, s1(A), s2(B), imm(bias)` | `18` | $C = \max(0, A \times B + \text{bias})$ |

## 2. Verification & Operator Fusion Pass (`ir_ai_fuse`)
1. **`ir_verify`:** Enforces `PTR(3)` handle types on all tensor operands and valid `bias` vreg on `28`.
2. **`ir_ai_fuse(IRModule m)`:** Matches adjacent `T_MATMUL(d1, A, B) -> T_ADD(d2, d1, bias) -> T_RELU(d3, d2)` within the same basic block and fuses them into a single `T_FUSED_LINEAR_RELU(d3, A, B, bias)`, replacing `d1` and `d2` with `NOP` (`0`), eliminating 2 intermediate tensor allocations and lowering static IR cost from `22 * W(b)` to `18 * W(b)`.

## 3. Execution Runtime (`stdlib/ai_ir.ydv`)
- `ai_fused_linear_relu_into` (single-pass cache-local Linear+Bias+ReLU)
- `ai_quantize_q8` / `ai_q8_matmul_into` (symmetric INT8 quantization)
- `ai_sparse_matmul_into` (thresholded zero-skipping sparse execution)
