# M109 Legacy Compiler Retirement Report

- **Production Default:** `compiler/qyn_native.ydv` routes all compatible executables (`want_leg == 0 && (want_ir_be == 1 || ir_compat == 1)`) through `qyn_ir_backend_compile_to_pe` by default, including `compiler/qyn_native.ydv` itself (`[IR-BACKEND] fns=238`).
- **Bootstrap Seed Retirement:** Replaced the M108 legacy-emitted `bootstrap/stage0/qyn_stage0_seed.exe` (`1,055,232 B`) with the verified Unified IR self-hosted compiler (`67A3CF55...`, `983,040 B`), so zero legacy emitter codegen is used in any bootstrap stage (`Stage 0 -> Stage 1 -> Stage 2 -> Stage 3`).
- **Honest Scope:** The legacy emitter functions remain in `compiler/qyn_native.ydv` strictly behind `--legacy-emitter` / `--dll` for PE DLL export directory generation and differential tests until DLL `.edata` support is added to `qyn_linker.ydv`.
