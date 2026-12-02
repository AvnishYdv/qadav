# M93 Native Codegen Report

- **Production Compiler Codegen ([compiler/qyn_native.ydv](file:///C:/Users/avnis/Downloads/Qadav/compiler/qyn_native.ydv)):** Direct Win64 x86-64 machine code generation with M93 compile-time constant folding (`48 B8 imm64` in-place folding in `qyn_try_direct_int_binop`) and `cpuid_leaf1_ecx`/`cpuid_leaf7_ebx` intrinsics.
- **IR-to-x64 Backend ([compiler/qyn_regalloc.ydv](file:///C:/Users/avnis/Downloads/Qadav/compiler/qyn_regalloc.ydv)):** `ir_codegen_x64` lowers register-allocated `IRModule` instructions (`CONST`, `MOV`, `ADD`, `SUB`, `MUL`, `SHL`, `RET`) into x86-64 machine code (`167` bytes for 7-op spilling test, `85` bytes for `o6_standalone_pe`).
- **Verification:** Both backends emit executables that run natively on Windows x86-64 with exact exit codes (`42`, `0`).
