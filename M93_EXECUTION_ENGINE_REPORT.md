# M93 Execution Engine Report

- **Chosen Execution Model:** Ahead-Of-Time (AOT) native Windows x86-64 PE32+ execution (`bin/qyn_native.exe`) with zero VM/JIT startup overhead.
- **Startup & Binary Size:** Standalone IR-compiled PE (`o6_standalone_pe.ydv`) is `1,536` bytes total (`85` bytes `.text`); full-runtime PE (`bin/qyn_native.exe`) is `530,944` bytes.
- **Call & Memory Efficiency:** Direct Win64 ABI `call rel32` for both concrete and monomorphized generic functions (`0-15 ms` for 2M calls), plus `VirtualAlloc`-backed arenas.
