# M110 DLL and `.edata` Implementation Report

- **Implementation:**
  - `compiler/qyn_regalloc.ydv` (`pe_write_exe_ex`): Added `is_dll`, `exp_tbl`, `exp_cnt` support in `sec_extra` (`64 B`). Sets `IMAGE_FILE_DLL` (`0x2022`), `SizeOfHeaders=1024`, `DllCharacteristics=0x8120`, Data Directory 0 (`Export Table RVA/Size`), `.edata` section (`0x40000040`), lexicographical sort + duplicate rejection (`-5`), `IMAGE_EXPORT_DIRECTORY` (`Base=1`), EAT, ENT, EOT, and `"qadav.dll\0"`.
  - `compiler/qyn_linker.ydv`: Extracted `_coff_link_objects_impl` shared by `coff_link_objects_raw` and `coff_link_objects_dll`.
  - `compiler/qyn_native.ydv`: Removed `export` (`k==95`) and `is_dll==0` exclusions from Unified IR, emitted `DllMain` (`mov eax, 1; ret`), and collected `export process` entries.
- **Runtime Validation:** Verified `LoadLibraryA`, `GetProcAddress` by name (`q_add`, `q_mul_sub`, `q_fadd`, `q_mem_sum`) and ordinal (`#1`), repeated load/unload (`FreeLibrary`), missing-export `NULL`, and duplicate-export rejection (`dup_reject_rc=3`).
