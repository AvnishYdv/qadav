# M95 Baseline Forensic Audit

**Audit Date:** 2026-12-02  
**Repository:** `C:\Users\avnis\Downloads\Qadav`  
**Checked-out Branch / HEAD:** `main` @ `d6dac693f43904e3b9d5d19787e4c5b133be0069`  
**Baseline Seed Binary:** `bin/qyn_native.exe` (`530,944` bytes, `SHA256 = 2AE5E735EBC5D424B8B8BC7020B71EDD760EA94401519451F3CA70722589F7EC`)

---

## 1. Confirmed Completed Work (M94 Baseline)
1. **Standalone Typed IR Module (`compiler/qyn_ir.ydv`):** Implemented (`IRModule`, `ir_mod_new`, `ir_emit`, `ir_verify` returning codes `0..6`, `ir_optimize` 8-pass optimizer, `ctx_get_i32` sign-extension fix) and tested (`scripts/test_m94_native_backend.ps1`).
2. **Standalone Linear-Scan RegAlloc & x86-64 Emitter (`compiler/qyn_regalloc.ydv`):** Implemented for opcodes `0..17, 19..21` with physical GPRs `0..4 -> RBX, RSI, RDI, R12, R13`, spill slots (`reg >= 100`), CFG backpatching, and dynamic `.text` `pe_write_standalone_exe`. Tested and independently verified with Python PE32+ header inspection.
3. **Standalone Narrow COFF Emitter & Linker (`compiler/qyn_linker.ydv`):** Implemented `coff_write_obj` and `coff_link_objects_to_pe` for single-`.text` `.obj` files, `REL32` (`4`) relocations, `ExitProcess` IAT, and error codes `-1..-4`. Tested (`linked.exe exit=42`).
4. **Native-First Build & CI (`Makefile`, `.github/workflows/ci.yml`):** Removed mandatory Go and LLVM-18 from default `make` targets and push/PR CI; isolated `legacy-go-*` targets.
5. **Reproducible 4-Stage Bootstrap & M88–M94 + QNMF Regressions:** `Stage0 == Stage1 == Stage2 == Stage3` verified (`2AE5E735...`); all M88–M94 and 5-seed QNMF suites pass.

## 2. Incomplete Work & Source/Report Contradictions
1. **Production Backend Cutover Incomplete:** `M94_COMPLETE_FORENSIC_IMPLEMENTATION_REPORT.md` describes unified pipeline integration, and `compiler/qyn_native.ydv` (`L5633-5730`) calls `qyn_fn_ir_reset` / `qyn_fn_ir_emit` / `qyn_fn_ir_run_pipeline`, **but** `qyn_native.ydv` does NOT import `qyn_ir.ydv`, `qyn_regalloc.ydv`, or `qyn_linker.ydv`. Final PE32+ machine code for `.ydv` programs is still emitted by the old direct source-to-x86-64 emitter in `qyn_native.ydv`.
2. **Missing `CALL` (Opcode 18) in `compiler/qyn_regalloc.ydv`:** Line 228 explicitly rejects `op == 18` (`when op < 0 || op > 21 || op == 18 { yield -1 . }`). Multi-function IR, Windows x64 ABI argument passing (`RCX, RDX, R8, R9` + stack args + 32-byte shadow space + 16-byte alignment), and recursive/nested calls are not yet implemented in `ir_codegen_x64`.
3. **Narrow COFF/PE32+ Linker (`compiler/qyn_linker.ydv`):** Supports only 1 `.text` section per `.obj`, only `REL32` (`4`) relocations, hardcoded entry point at `RVA 4096` (start of `obj[0]`), and only `ExitProcess` in `.idata`. Missing `.data` and `.rdata` sections, `ADDR64` (`1`) / `ADDR32NB` (`3`) relocations, entry-point symbol (`main`) resolution, and general multi-symbol import tables.
4. **External Host Toolchains:** `clang`, `dotnet`, and `javac` are externally `BLOCKED` on the host machine (not required by Qadav). `python` is used only for independent binary/PE32+ verification in test scripts.

## 3. Unused / Disconnected Modules in Production Path
- `compiler/qyn_ir.ydv`: Tested via `scripts/test_m94_native_backend.ps1`, not imported by `compiler/qyn_native.ydv`.
- `compiler/qyn_regalloc.ydv`: Tested via `scripts/test_m94_native_backend.ps1`, not imported by `compiler/qyn_native.ydv`.
- `compiler/qyn_linker.ydv`: Tested via `scripts/test_m94_native_backend.ps1`, not imported by `compiler/qyn_native.ydv`.

## 4. Reproducible Risks & Defects Identified
1. **Multi-function IR / `CALL` gap:** Cannot compile multi-function `.ydv` programs through `qyn_regalloc.ydv` until `CALL` (opcode 18) and multi-function `IRModule` / symbol emission are implemented.
2. **Division-by-zero / Signed arithmetic edge cases in `ir_codegen_x64`:** Need explicit audit and safe handling/testing for `DIV`/`MOD` (`6, 7`), negative immediates, and `CMP_LT`/`CMP_EQ`.
3. **Entry-point & Global Data Linking:** `coff_link_objects_to_pe` currently assumes `main` is at offset `0` of `obj_paths[0]`'s `.text` and has no `.data`/`.rdata` merging.
4. **Self-Hosting Cutover Risk:** Switching `qyn_native.ydv` directly to the new IR->RegAlloc->COFF->PE32+ backend must preserve 100% of existing M88–M94 language features (generics, arrays, records, variants, DLL exports, TLS/crypto, QNMF) during bootstrap. Therefore, differential testing against the existing emitter is mandatory before full cutover.
