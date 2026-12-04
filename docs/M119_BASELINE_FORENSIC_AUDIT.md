# M119 Baseline Forensic Audit

**Starting Commit:** `d15e52a2a9d488f5e4d5db45c9fd93eb8115a97c` (`main`, clean single worktree `C:/Users/avnis/Downloads/Qadav`)  
**Verified Baseline Compiler:** `bin/qyn_native.exe` (`SHA256=1F50826ECB5341663F6F9DCC76416B715F28DF2D80AC734D2EAB51B4E2629B37`, `1,189,376` bytes, `[IR-BACKEND] fns=250`)

---

## 1. Baseline Reproduction Results (Before Any M119 Edits)

1. **M119-A (`Box<Box<int64>>` without space):**
   - Command: `bin\qyn_native.exe TMP\m119_repro\repro_a.ydv -I stdlib --ir-backend -o TMP\m119_repro\repro_a.exe`
   - Observed: **`REPRO_A_RC=23`** (`ir_verify` failure).
   - Root cause found in `compiler/qyn_native.ydv`: Lexer emits `tok_kind = 47` for `'>>'` (`L1603`), whereas `_ir_be_parse_targs` (`L7367, L7375`) checked `46` (`'<<'`).
2. **M119-B (`import option;` with unbraced single-statement `match` arms):**
   - Command: `bin\qyn_native.exe TMP\m119_repro\repro_b.ydv -I stdlib --ir-backend -o TMP\m119_repro\repro_b.exe`
   - Observed: **`REPRO_B_RC=13`** (`Compiler Error (code=13): missing main entry point at line 34, col 1`).
   - Root cause found in `compiler/qyn_native.ydv`: Both frontend `match` and Unified IR `match` (`L8348, L8396`) assume `{ ... }` braced arms or mis-sync on unbraced `| Some(v) => yield v ·`.
3. **M119-C (Windows x64 ASan/TSan):**
   - Host has no Windows SDK / MSVC / GCC / MinGW; `clang` lacks libc/WinSDK headers; native Qadav compiler has no shadow-memory ASan or happens-before TSan instrumentation pass.
