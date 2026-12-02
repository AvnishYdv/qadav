# M95 Implementation Report

**Baseline:** M94 (`d6dac693f43904e3b9d5d19787e4c5b133be0069`)  
**Status:** Implemented, Tested, and Bootstrapped (`Stage1 == Stage2 == Stage3 = A6EC42A7BC74170CBE0B01BBE1DF87560A09AFD24BCA6D55E358B047ECB3D718`)

## 1. Summary of Engineering Changes
1. **Production Module Integration (`compiler/qyn_native.ydv`):**
   - Added `import qyn_linker .` (transitively importing `qyn_regalloc.ydv` and `qyn_ir.ydv`) directly into `compiler/qyn_native.ydv` so `bin/qyn_native.exe` embeds and executes the real IR, register allocation, x86-64 codegen, COFF `.obj`, and PE32+ linker pipeline.
   - Added `--ir-backend` (full Typed-IR -> `ir_verify` -> `ir_optimize` -> `regalloc_run` -> `ir_codegen_x64_fn` -> `ir_patch_calls` -> `coff_write_obj_ex` -> `coff_link_objects_raw` -> PE32+ executable), `--no-opt` (differential unoptimized IR), and `--link` (direct multi-object COFF-to-PE32+ CLI linking).
   - Preserved the legacy direct emitter as the default path for full-language features (`record`, `variant`, `array<T>`, `tensor`, DLL exports, Schannel TLS, QNMF, and self-hosting `qyn_native.ydv`).
2. **Complete Opcode 18 (`CALL`) & Windows x64 ABI (`compiler/qyn_ir.ydv`, `compiler/qyn_regalloc.ydv`):**
   - Implemented `ARG_SET` (`flags=1`), `GET_PARAM` (`flags=2`), and `CALL` (`flags=0`) with Windows x64 ABI (`RCX, RDX, R8, R9` + stack arguments `[rsp+32+...]`, 32-byte shadow space, 16-byte aligned `sub rsp, 520` prologue, callee-saved GPR preservation `RBX, RSI, RDI, R12, R13`, and `RAX` return).
   - Implemented `ir_patch_calls` for intra-module function calls and recursion.
   - Fixed `ir_verify` for immediate shifts (`SHL`/`SHR` with `s2=-1, imm>0`).
3. **Register Allocator Correctness (`compiler/qyn_regalloc.ydv`, `compiler/qyn_ir.ydv`):**
   - Added `iv_start` ascending sort before linear-scan allocation (`regalloc_run`).
   - Added loop-aware live-range extension across backward CFG edges (`JMP` to earlier blocks).
   - Guarded `ir_optimize` constant/copy propagation & DCE on multi-block loops (`m.block_cnt == 1`) to preserve loop semantics.
4. **Multi-Section COFF & PE32+ Linker (`compiler/qyn_linker.ydv`, `compiler/qyn_regalloc.ydv`):**
   - Added `coff_write_obj_ex`, `pe_write_exe_ex`, and `coff_link_objects_raw` supporting `.text`, `.rdata`, `.data`, and `.idata` sections, `REL32` (`4`), `ADDR32NB` (`3`), and `ADDR64` (`1`) relocations, dynamic `"main"` entry-point resolution, and error codes `-1..-4`.
5. **CI & Build (`Makefile`, `.github/workflows/ci.yml`):**
   - Added `test-m95` (`scripts/test_m95_production_backend.ps1`) to default `test` and CI push/PR jobs.

## 2. Classification
- **Implemented & Tested & Independently Verified:** Production `--ir-backend` (for integer/control-flow/CALL/recursion programs), `--no-opt`, `--link`, opcodes `0..21`, Win64 6-arg ABI, 10-var spill pressure, multi-section COFF->PE32+ linking, 4-stage bootstrap.
- **Partially Implemented (Scope Boundary):** Full-language lowering (`record`, `variant`, `array<T>`, `tensor`, DLL exports) through `--ir-backend` (these still use the preserved direct emitter by default).
