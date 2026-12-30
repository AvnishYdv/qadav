# QADAV LANGUAGE ARCHITECTURE

## 1. Compiler Pipeline (`compiler/`)
- `compiler/qyn_native.ydv`: Lexer, recursive-descent parser, semantic & N1/N2 ownership/borrowing/RAII checker, Unified IR lowering, and `--legacy-only-ir` backend.
- `compiler/qyn_ir.ydv`: SSA/Unified IR construction, constant folding, DCE, CSE, LTO/DFE, and AVX2 auto-vectorization passes.
- `compiler/qyn_regalloc.ydv`: Target-parameterized Win64 (`RCX, RDX, R8, R9`, `XMM0..3`) and System V AMD64 (`RDI, RSI, RDX, RCX, R8, R9`, `XMM0..7`) register allocation and 16-byte stack frame alignment.
- `compiler/qyn_linker.ydv`: Native PE32+ (`.edata` DLL & `.idata`), ELF64 (`ET_EXEC`/`ET_DYN` + GOT/PLT), and Mach-O 64 (`libSystem.B.dylib` + `LC_CODE_SIGNATURE`) linking without external `gcc`/`clang`/`lld`.
- `compiler/qyn_incremental.ydv` & `compiler/qyn_stage1_boot.ydv`: Incremental build cache and pure-Qadav Stage0-independent bootstrap driver.

## 2. Runtime & Standard Library (`internal/qadav_native/`, `stdlib/`)
- **OS Abstraction:** `rt_os.ydv`, `rt_posix.ydv`, `rt_linux.ydv`, `rt_macos.ydv`, `rt.ydv`.
- **Memory & Safety:** `memory.ydv` (`QSlab`, `QRegion`, `MemTracker`), `automem.ydv`, automatic RAII `Drop` emission (`qyn_sym_pop_scope`).
- **54 Stdlib Modules:** Including `ai_ir.ydv`, `nn_native.ydv`, `qnmf_v8.ydv`, `transformer_native.ydv`, `gpu_accel.ydv`, `quantum_neutral.ydv`, `db_native.ydv`, `http.ydv`, `json.ydv`, `csv.ydv`, `ed25519.ydv`, `concurrency.ydv`, `collections.ydv`, `linear_algebra.ydv`, `patents_ext.ydv`.

## 3. Developer Toolchain (`tools/`)
- `qyn_cli.exe` (`new/init/build/run/test/bench/check/clean/version/doctor`), `qadav_build.exe`, `qpk.exe` (SemVer, SHA3-256, Ed25519), `qadav_lsp.exe` (JSON-RPC 2.0), `qadav_dbg.exe` (Win64 `.qdbg v2` / Linux `ptrace`), `qadav_boot.exe`.
