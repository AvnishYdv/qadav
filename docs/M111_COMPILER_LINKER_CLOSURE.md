# M111 — Compiler & Linker Closure (Qadav v1.0)

## Summary
M111 closed the remaining Unified IR PE32+ `.idata` import gaps and developer-tool compilation blockers so that `compiler/qyn_native.ydv` compiles itself (3-generation fixed point) and all 4 developer tools (`qyn_cli`, `qadav_lsp`, `qadav_dbg`, `qpk`) via `--ir-backend` without legacy fallback (`rc=24`).

## Implemented Changes
1. **18-Import `KERNEL32.dll` `.idata` in Unified IR (`compiler/qyn_regalloc.ydv`, `compiler/qyn_linker.ydv`, `compiler/qyn_native.ydv`):**
   - Expanded `pe_write_exe_ex` `.idata` from `13` imports (`512 B`) to `18` imports (`1024 B`), adding `CreateProcessA`, `WaitForSingleObject`, `GetExitCodeProcess`, `CreateDirectoryA`, and `CreateThread`.
   - Removed the `has_pset == 1 && has_vfree == 0` / missing-Win32-API fallback that previously caused `rc=24` on all 4 developer tools.
2. **Unified IR EXE, DLL & Multi-Object Linking:**
   - Preserved M110 native PE32+ `.edata` export directory (`coff_link_objects_dll`) and multi-object COFF linking (`coff_link_objects_raw`) in `compiler/qyn_linker.ydv`.

## Verification
- `scripts/test_m115_v1_release_audit.ps1`: `TOOLS_IR_BUILT=4/4 (qyn_cli, qadav_lsp, qadav_dbg, qpk) | CLI_SMOKE=OK` (`PASS`).
- `scripts/test_m110_dll_gc_ckpt_avx2.ps1`: `DLL_IR_OK chars=0x2022 edata_rva=0x5000 edata_sz=123 add=42 ms=40 fadd=4.25 mem=100 dup_reject_rc=3`, `LINKER_MULTI_OBJ_OK`, `LINKED_MULTI_OBJ_RUN rc=42` (`5/5 PASS`).
- Non-Windows execution (ELF64 Linux / Mach-O macOS) remains `BLOCKED` on this Windows host (`WSL_RC=50`, no macOS hardware).
