# M93 Next Milestone Recommendation (M94)

1. **Dynamic PE `.text` Expansion (`>512 KB`):** `.text` in `bin/qyn_native.exe` is at `414,935 / 524,288` (`79.1%`). Move `.rdata`/IAT RVAs to dynamic offsets (`1 MB`+ `.text`) so full `qyn_ir` + `qyn_regalloc` + `qyn_incremental` can be integrated directly inside `qyn_native.exe` as a single unified binary.
2. **Full Multi-Object Static Linker:** Extend `internal/qadav_native/linker.ydv` + `qyn_regalloc.ydv` to link multiple COFF `.obj` modules into one PE32+ executable.
3. **Traits / Closures & Auto-Vectorized Loops:** Lower `for ... in ...` numeric reductions into AVX2/FMA loops when `cpuid_leaf7_ebx()` confirms AVX2 support.
