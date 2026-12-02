# M96 COFF Linker Validation

**Milestone:** M96  
**Primary Source:** `compiler/qyn_linker.ydv` (`coff_link_objects_raw`, `coff_link_objects_to_pe`, `_lnk_memcpy`)  

## 1. Enhancements & Bug Fix
1. **`.bss` (`0xC0000080`) Section Merging:** `coff_link_objects_raw` now tracks `bss_cur`, assigns `sec_kind = 4`, computes `data_tot = data_cur + bss_cur`, sets `has_extra = 1` when `bss_cur > 0`, and resolves `.bss` symbol RVAs to `data_rva + data_cur + so`.
2. **Critical `data_tot` Fix:** Fixed line 366 of `compiler/qyn_linker.ydv` where `sec_ex[24]` previously passed `data_cur` instead of `data_tot` to `pe_write_exe_ex`, which caused `.bss`-only linked executables to fault (`0xC0000005`).
3. **`_lnk_memcpy` Helper:** Deduplicated `.text`, `.data`, and `.rdata` section copy loops into `_lnk_memcpy`.

## 2. Verification Results
- **M96 TEST 6 (`test_m96_unified_compiler.ps1`):** Linked `ob_bss.obj` (16-byte `.bss` symbol `bss_slot`) + `ob_main.obj` (`mov eax, [rip+disp32]; add eax, 77; ret`) -> `bss_linked.exe` exited with `77` (`PASS`).
- **M95 TEST 4 (`test_m95_production_backend.ps1`):** 4-section `.text/.rdata/.data/.idata` link + `EP=0x1006` + `bad_reloc=-4` (`PASS`, `exit=42`).
- **M94 TEST 4 (`test_m94_native_backend.ps1`):** Multi-object link + error codes `-1..-4` (`PASS`, `linkedExit=42`).
