# M95 IR-to-Native Pipeline Trace

## Production Call Chain (`--ir-backend`)
1. **CLI Entry (`main` in `compiler/qyn_native.ydv`):** Parses `--ir-backend`, `--no-opt`, `--link`, `--emit-ir`, `--incremental`, `--budget` via `qyn_parse_cli_io_ex`.
2. **Frontend (`qyn_compile_source_to_pe_buf_ex`):**
   - `qyn_lex` -> tokenizes `.ydv` source (`ctx_tok_kind`, `ctx_tok_soff`, `ctx_tok_slen`).
   - `qyn_parse_process` -> typechecks, enforces borrow/alias (`code=19`), stack-frame cap (`code=18`), and per-fn IR verification (`code=23`).
3. **IR Lowering (`qyn_ir_backend_compile_to_pe`):**
   - Pass 1 indexes all `process` names and locates `"main"` (`main_idx`).
   - `_ir_be_block` / `_ir_be_expr` lower parameters (`op=18, flags=2`), locals, expressions, `when/otherwise` (`op=20, 19`), `cycle` loops (`op=19, 20`), `CALL` (`op=18, flags=1` + `flags=0`), and `yield` (`op=21`) into `IRModule` (`ir_mod_new`).
4. **IR Verification (`ir_verify` in `compiler/qyn_ir.ydv`):** Rejects malformed IR (codes `1..6` -> compiler exit `23`).
5. **IR Optimization (`ir_optimize` in `compiler/qyn_ir.ydv`):** Runs ConstFold, ConstProp/CopyProp (single-block), StrengthRed, CSE, CFG-Simp, DCE (skipped when `--no-opt` is passed).
6. **Register Allocation (`regalloc_run` in `compiler/qyn_regalloc.ydv`):** Computes live intervals, extends ranges across backward loop edges, sorts by `iv_start`, assigns physical GPRs `0..4` (`RBX, RSI, RDI, R12, R13`) or spills (`reg >= 100`).
7. **x86-64 Codegen (`ir_codegen_x64_fn` + `ir_patch_calls`):** Emits 16-byte aligned Win64 prologue (`sub rsp, 520`), saves `RCX/RDX/R8/R9`, emits x86-64 instructions for opcodes `0..21`, patches intra-module `CALL` `E8 rel32` and CFG jumps.
8. **COFF Object & PE32+ Linking (`coff_write_obj_ex` -> `coff_link_objects_raw` -> `pe_write_exe_ex`):** Emits `<out>.obj`, resolves `"main"` `AddressOfEntryPoint`, links sections, and writes the final PE32+ executable.

## Observed Instrumentation Trace (`50`-fn program)
```text
[IR-BACKEND] fns=50
 code_B=4108
```
- Intermediate `.obj` emitted: `4,195` bytes (`ir50_0.exe.obj`)
- Linked PE32+ `.exe` emitted: `5,632` bytes (`ir50_0.exe`)
