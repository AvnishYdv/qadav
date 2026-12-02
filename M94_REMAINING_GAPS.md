# M94 Remaining Gaps & Next Highest-Value Actions

## 1. Verified Closed in M94
- Unified `qyn_fn_ir_*` pipeline integrated into `compiler/qyn_native.ydv`
- Real physical x86-64 GPR allocation (`RBX, RSI, RDI, R12, R13`) + spilling + opcodes `0..21` in `compiler/qyn_regalloc.ydv`
- Signed `-1` sentinel decoding (`ctx_get_i32`) fixed in `compiler/qyn_ir.ydv`
- Multi-object COFF `.obj` emitter & PE32+ linker (`compiler/qyn_linker.ydv`)
- Native-first `Makefile` and `.github/workflows/ci.yml` (zero mandatory Go/LLVM)
- Clean 4-stage reproducible bootstrap (`Stage0 == Stage1 == Stage2 == Stage3`)

## 2. Remaining Gaps (Honest Assessment)
1. **Direct x86-64 Backend Cutover in `qyn_native.ydv`:** `qyn_fn_ir_run_pipeline` performs per-function IR lowering, verification (`code=23`), constant folding, and linear-scan register allocation, while final machine-code emission in `qyn_native.ydv` still uses the existing direct x86-64 emitter for full language feature parity (`--emit-ir` diagnostics can also be expanded to print full IR dumps on stdout).
2. **COFF Linker Scope:** `compiler/qyn_linker.ydv` supports 1 `.text` section per `.obj`, `REL32` relocations, and `ExitProcess` IAT resolution; multi-section `.data`/`.rdata` relocations and external DLL import tables beyond `ExitProcess` remain future work.
3. **Host External Toolchains:** `clang`, `dotnet`, and `javac` are externally `BLOCKED` on the host machine (not required by Qadav).
4. **Next Highest-Value Action (M95):** Route `qyn_native.ydv`'s final codegen directly through `qyn_regalloc.ydv` + `qyn_linker.ydv` for multi-module `.obj` compilation so `--incremental` caches per-module `.obj` artifacts rather than whole-program `.exe` outputs.
