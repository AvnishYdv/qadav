# M93 Compiler Architecture Map

**Repository:** `C:\Users\avnis\Downloads\Qadav`  
**Primary Native Compiler:** `bin/qyn_native.exe` (`530,944` bytes, SHA256 `975D545B33F03726F48D7D50AC078E9A58B70CC1587296F8493934851DB49693`)

## Actual Compilation Pipelines in Live Repository

| Pipeline | Entry Point | Stages | LLVM / Clang / LLD | Status |
|---|---|---|---|---|
| **1. Production Self-Hosted Native Pipeline** | `bin/qyn_native.exe` (`compiler/qyn_native.ydv`) | `qyn_load_mod_dfs` → `qyn_lex` → `qyn_preregister_fns` → Single-pass Parser/Typechecker/Monomorphizer → Direct x86-64 Machine Code Emitter → PE32+ Emitter (`.exe`/`.dll`) | **None (0% LLVM)** | **PRODUCTION / BOOTSTRAPPED** (`BIN==S1==S2==S3==S4`) |
| **2. Self-Host Frontend + LLVM IR Path** | `selfhost/codegen.ydv` (`codegen.exe`) | `lexer.ydv` → `parser.ydv` → `ast_nodes.ydv` → `checker.ydv` → `codegen.ydv` (`emit-llvm`) | **LLVM IR + Clang/LLD** (externally blocked on host) | **LEGACY / COMPARISON** |
| **3. PowerShell Native Prototype** | `compiler/qyn_native.ps1` + `*.psm1` | PowerShell lexer/encoder/PE serializer | None | **SUPERSEDED** by `bin/qyn_native.exe` |
| **4. Internal Native Modules** | `internal/qadav_native/` (`cir.ydv`, `linker.ydv`, `pe.ydv`, `nn_avx2.ydv`) | Epistemic CIR math, COFF validation/reloc loop, PE helpers, AVX2 kernels | None | **MODULAR SUBSYSTEMS** |

## Subsystem Audit (Where Gaps Exist at M93 Start)
- **IR & Optimization:** `compiler/qyn_native.ydv` currently lowers directly from tokens to x86-64 machine code (only `qyn_try_direct_int_binop` folds simple 2-operand integer ops). No typed Native IR, IR verifier, register allocator, or optimization passes exist yet in `compiler/qyn_native.ydv`.
- **PE Capacity:** `.text` is fixed at `524,288` bytes (`78.4%` used: `410,799 / 524,288`), and `fn_table` is capped at `512` functions.
- **Hardware Awareness:** No runtime `CPUID` feature detection (`SSE2`/`AVX2`/`FMA`) in `compiler/qyn_native.ydv`.
- **Incremental Build:** `qyn_load_mod_dfs` + `qyn_compile_source_to_pe_buf_ex` performs full rebuilds every time with no dependency cache or invalidation.
- **M92 Residual:** `for ... in ...` lacks a compile-time mutation guard against `arr_push`/`vec_push` on the iterated collection.
