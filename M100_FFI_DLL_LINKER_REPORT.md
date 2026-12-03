# M100 FFI & DLL Linker Report

**Status:**
- **Unified IR `KERNEL32.dll` `declare` FFI (12 Win32 APIs):** **Implemented & Verified**.
- **Non-KERNEL32 `declare` (`WS2_32.dll`, `Secur32.dll`, `pe_set_*`, `qadav_free`) & `--dll` `.edata`:** **Legacy-Only** (routed cleanly by `_qyn_is_ir_compatible`).

## 1. Implementation
- **`compiler/qyn_regalloc.ydv` (`pe_write_exe_ex`) & `compiler/qyn_linker.ydv` (`coff_link_objects_raw`):**
  - Expanded `.idata` from 4 to **12 null-terminated `KERNEL32.dll` IAT/ILT entries**: `ExitProcess`, `GetStdHandle`, `WriteFile`, `VirtualAlloc`, `CreateFileA`, `ReadFile`, `CloseHandle`, `GetFileSize`, `DeleteFileA`, `GetTickCount64`, `Sleep`, `GetCommandLineA`.
- **`compiler/qyn_native.ydv`:**
  - Added `CALL_IAT` (`op=18, flg=3`) lowering for all 12 Win32 APIs + `pe_get_byte` + `qadav_alloc`, plus 14-entry COFF symbol table.

## 2. Verification (`scripts/test_m100_unified_completion.ps1` TEST 5)
- `declare i64 @GetTickCount64()`, `@CreateFileA`, `@CloseHandle`, `@DeleteFileA` compiled via `--ir-backend`, created and deleted real file on disk, exited `42` (`b=0 exit=42`).
