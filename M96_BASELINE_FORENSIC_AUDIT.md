# M96 Baseline Forensic Audit

**Audit Date:** 2026-12-02  
**Repository:** `C:\Users\avnis\Downloads\Qadav`  
**Checked-out Branch / HEAD:** `main` @ `3db61c95829c2af424bff22b445f5c59956572df` (M95 baseline `61f012e` + post-M95 CI/script cleanups `cddde6d`, `b459842`, `3db61c9`)  
**Seed Binary:** `bin/qyn_native.exe` (`530,944` bytes, `SHA256 = A6EC42A7BC74170CBE0B01BBE1DF87560A09AFD24BCA6D55E358B047ECB3D718`)

---

## 1. Existing Implementation & Verified Working Functionality
- `compiler/qyn_native.ydv`: Imports `qyn_linker.ydv` (and transitively `qyn_regalloc.ydv`, `qyn_ir.ydv`). Default CLI path still routes final PE32+ generation through the legacy direct emitter (`qyn_compile_source_to_pe_buf_ex`, fixed 512 KB `.text` cap `524,800` / `530,944` B PE). `--ir-backend`, `--no-opt`, and `--link` invoke `qyn_ir_backend_compile_to_pe` and `coff_link_objects_raw`.
- `compiler/qyn_ir.ydv`: Opcodes `0..21`, `ir_verify` (`0..6`), `ir_optimize`, `ir_get_i32`.
- `compiler/qyn_regalloc.ydv`: Sorted linear-scan `regalloc_run` with loop-aware live-range extension, physical GPRs `0..4 -> RBX, RSI, RDI, R12, R13`, Win64 `CALL` (`op=18`), and `pe_write_exe_ex`.
- `compiler/qyn_linker.ydv`: `coff_write_obj_ex`, `coff_link_objects_raw` (`.text`, `.rdata`, `.data`, `.idata`, `REL32`, `ADDR32NB`, `ADDR64`, `"main"` EP, error codes `-1..-4`).
- `Makefile` & `.github/workflows/ci.yml`: Native-first self-hosted bootstrap and M92/M94/M95 tests with zero Go/LLVM/external action dependencies.

## 2. Incomplete Functionality & Known Defects Identified in Phase A
1. **IR Backend Not Default:** Normal compilation (`bin/qyn_native.exe foo.ydv -o foo.exe`) still uses the old direct emitter unless `--ir-backend` is passed.
2. **Fixed `520`-Byte Stack Frame in `compiler/qyn_regalloc.ydv` (`L264`, `L492`):** `sub rsp, 520` / `add rsp, 520` is hardcoded. Functions with `>26` spilled variables or large `ALLOCA`s (`alloca_off > 256`) collide with `[rsp + 256 + imm*8]` (`ARG_SET` scratch) or overflow `[rsp]` below the stack frame.
3. **Language Feature Parity Gaps in `qyn_ir_backend_compile_to_pe` (`compiler/qyn_native.ydv`):**
   - Missing `%` (`MOD`, opcode 7), `<<` (`SHL`, opcode 11), `>>` (`SHR`, opcode 12), `!=`, `<=`, `>=`.
   - Missing `break` / `continue` in `cycle` loops, `for i in a..b` range loops, top-level `int64` global constants/variables, and `&&` / `||` conditions.
   - Missing `record`, `variant`, `match`, `array<T>`, `tensor`, generics, `export` DLLs, and `extern` FFI in the IR backend (still handled by the legacy direct emitter).
4. **COFF Linker `.bss` & Import Coverage (`compiler/qyn_linker.ydv`):**
   - Missing `.bss` (`0xC0000080`) zero-initialized section merging and `VirtualAlloc` / `GetStdHandle` / `WriteFile` IAT entries alongside `ExitProcess`.
5. **Self-Hosting `.text` Capacity (`524,800` B in `qyn_native.ydv`):**
   - The legacy direct emitter's fixed 512 KB `.text` cap (`code=15`) is nearly full (~520 KB), leaving minimal headroom for adding IR parity features into `qyn_native.ydv` unless kept compact or migrated to dynamic PE sizing.

## 3. External Dependencies
- **Bootstrap / Runtime / Ordinary `.ydv` Compilation:** `bin/qyn_native.exe` + Windows `kernel32.dll` only (zero Go, LLVM, Clang, C/C++, Python, Rust).
- **Optional Test Validation:** PowerShell + Python (`struct` PE32+ binary inspection). `clang`, `dotnet`, `javac` are externally `BLOCKED` on host.
