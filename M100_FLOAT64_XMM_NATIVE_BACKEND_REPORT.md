# M100 Float64 / XMM Native Backend Report

**Status:** **Implemented, Native-Executable Verified, Differential Tested** through Unified IR → Verifier → Optimizer → XMM RegAlloc → SSE2 x86-64 → COFF → PE32+.

## 1. Implementation Details
- **`compiler/qyn_ir.ydv`:** Preserved `F64` (`ty=2`), added opcodes `23=I2F` (`CVTSI2SD`) and `24=F2I` (`CVTTSD2SI`), excluded `F64` from integer constant folding / `SHL` strength reduction in `ir_optimize`, and updated DCE `v_used`.
- **`compiler/qyn_regalloc.ydv`:**
  - Separate XMM register class (`XMM2..XMM5`, `v_reg=100..103`) in `regalloc_run` with live-across-CALL spill safety and `[rbp - (sp+5)*8]` XMM spilling.
  - Emits real SSE2 instructions in `ir_codegen_x64_fn`: `MOVSD` (`F2 0F 10`/`11`), `ADDSD` (`F2 0F 58 C1`), `SUBSD` (`F2 0F 5C C1`), `MULSD` (`F2 0F 59 C1`), `DIVSD` (`F2 0F 5E C1`), NaN-safe `UCOMISD` (`66 0F 2E C1` + `setb/sete` + `setnp` + `and`), `CVTSI2SD` (`F2 48 0F 2A C0`), `CVTTSD2SI` (`F2 48 0F 2C C0`), `MOVQ` (`66 48 0F 6E`/`7E C0`), and Win64 ABI `ARG_SET`/`GET_PARAM`/`CALL`/`RET`.
- **`compiler/qyn_native.ydv`:** Literal `k == 4` (`qyn_parse_float_bits`), unary `-`, `I2F` int-to-float promotion, `float64` params (`pir_t=2`) & returns, `array<float64>` & `record` `float64` fields.

## 2. Verification (`scripts/test_m100_unified_completion.ps1` TEST 3)
- `fadd(float64, float64) -> float64`, 6+ live XMM values (spilling), negative `-1.5`, division, NaN (`0.0/0.0`), Infinity (`1.0/0.0`), mixed `int64 + float64`: `b=(0,0) exit=(42,42)` (`[IR-BACKEND]` vs `--legacy-emitter`).
