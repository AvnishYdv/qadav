# M110 Native Linker Validation Report

- **Implementation (`compiler/qyn_linker.ydv`, `compiler/qyn_regalloc.ydv`):**
  - `coff_write_obj_ex` emits multi-section COFF `.obj` (`.text`, `.data`, `.rdata`, `.bss` merging, `REL32`, `ADDR32NB`, `ADDR64`).
  - `_coff_link_objects_impl` parses COFF headers, validates machine `0x8664`, section bounds, relocation types, duplicate symbols (`-2`), undefined symbols (`-3`), and duplicate exports (`-5`), and links into PE32+ EXE (`coff_link_objects_raw`) or DLL (`coff_link_objects_dll`).
- **Measured Tests (`scripts/test_m110_dll_gc_ckpt_avx2.ps1`):**
  - Multi-object linking (`tmp_m110_o1.obj` + `tmp_m110_o2.obj` cross-object `REL32` call): `LINKER_MULTI_OBJ_OK`, executed `LINKED_MULTI_OBJ_RUN rc=42`.
  - Missing object (`-1`) and duplicate symbol (`-2`) rejected cleanly.
  - `.bss` zero-init & merging verified in `test_m96_unified_compiler.ps1` (`linked_exit=77`).
