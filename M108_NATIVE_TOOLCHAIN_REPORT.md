# M108 Native Toolchain Report

**Date:** 2026-12-03

- **Windows x64 PE32+:** Fully independent native codegen (`qyn_regalloc.ydv`) and COFF/PE32+ internal linker (`qyn_linker.ydv`), zero LLVM/Clang/LLD.
- **New M108 Codegen:** `pe_set_u16` (`66 89 08`), `pe_set_u32` (`89 08`), `cpuid` (`op=29`), and 256-bit VEX AVX2 (`op=30`).
- **Linux ELF64 & macOS Mach-O 64:** Structurally emitted (`M103`); host execution unverified on Windows.
