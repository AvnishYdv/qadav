# M93 Native IR Architecture

**Module:** [compiler/qyn_ir.ydv](file:///C:/Users/avnis/Downloads/Qadav/compiler/qyn_ir.ydv)
- **Typed 3-Address IR (`IRModule`):** Types `0=VOID, 1=I64, 2=F64, 3=PTR, 4=BOOL`; 17 opcodes (`NOP, CONST, MOV, ADD, SUB, MUL, DIV, SHL, CMP_LT, CMP_EQ, LOAD, STORE, ALLOCA, CALL, JMP, BR_COND, RET`).
- **IR Verifier (`ir_verify`):** Rejects invalid opcodes (`1`), type mismatches (`2`), invalid branch targets (`3`), unreachable blocks (`4`), missing block terminators (`5`), and out-of-range vregs/operands (`6`).
- **Optimization Passes (`ir_optimize`):** Constant folding, constant propagation, copy propagation, power-of-2 strength reduction (`*2/4/8 -> << 1/2/3`), local CSE, constant-condition CFG simplification, and backward liveness DCE (`before=6` -> `after=2` instructions).
