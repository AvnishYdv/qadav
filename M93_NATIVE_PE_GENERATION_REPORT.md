# M93 Native PE Generation Report

- **Production PE32+ Emitter (`compiler/qyn_native.ydv`):** Emits full Windows PE32+ `.exe` and `--dll` (`.edata` export directory) images (`530,944` bytes) with KERNEL32/WS2_32/Secur32/Crypt32 IATs.
- **Standalone Minimal PE32+ Emitter (`compiler/qyn_regalloc.ydv` -> `pe_write_standalone_exe`):** Emits a `1,536`-byte Windows PE32+ executable (`512`B headers + `512`B `.text` + `512`B `.idata` importing `ExitProcess` from `KERNEL32.dll`).
- **Verification:** `o6_standalone_pe.ydv` generated `tmp_o6_out.exe` (`85` bytes `.text`) from `IRModule`, which executed on Windows with `exit=42`.
