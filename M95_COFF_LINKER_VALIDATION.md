# M95 COFF & PE32+ Linker Validation (`compiler/qyn_linker.ydv`)

## 1. Implemented Linker Capabilities
- **COFF Emitter (`coff_write_obj`, `coff_write_obj_ex`):** Emits standard AMD64 (`0x8664`) COFF `.obj` files with `.text` (`0x60000020`), `.data` (`0xC0000040`), `.rdata` (`0x40000040`), `IMAGE_RELOCATION` records, `IMAGE_SYMBOL` records (`IMAGE_SYM_CLASS_EXTERNAL`), and COFF string table.
- **Multi-Object Linker (`coff_link_objects_raw`, `coff_link_objects_to_pe`, CLI `--link`):**
  - Validates COFF AMD64 magic (`0x8664`), section count (`1..16`), and file bounds (`-1` on malformed/missing `.obj`).
  - Merges `.text`, `.rdata`, and `.data` across multiple `.obj` files into 4KB-aligned PE32+ virtual sections (`RVA 0x1000`, `rdata_rva`, `data_rva`, `idata_rva`).
  - Resolves `"main"` symbol RVA as `AddressOfEntryPoint` (verified `EP = 0x1006` when `main` is in `o2.obj`).
  - Resolves `IMAGE_REL_AMD64_REL32` (`4`), `IMAGE_REL_AMD64_ADDR32NB` (`3`), and `IMAGE_REL_AMD64_ADDR64` (`1`); rejects unsupported relocation types with `-4`, duplicate symbols with `-2`, and undefined symbols with `-3`.
  - Emits 2-section (`.text`, `.idata`) or 4-section (`.text`, `.rdata`, `.data`, `.idata`) PE32+ executables via `pe_write_exe_ex`.

## 2. Independent Verification (Python `struct` PE32+ Inspector)
- `bin/qyn_native.exe --link tmp_m95_test/o1.obj tmp_m95_test/o2.obj -o tmp_m95_test/cli_linked.exe`:
  - `PE4_OK 0x1006 ['.text', '.rdata', '.data', '.idata']`
  - Executed `cli_linked.exe`: `exit=42` (`o2.obj` `main` loaded `gval=37` from `o1.obj` `.data` via `REL32`, added `5`, called `ExitProcess(42)`).
- Error rejection verified: missing/invalid `.obj` (`-1`), duplicate symbol (`-2`), undefined symbol (`-3`), unsupported reloc `99` (`-4`).

## 3. Known Scope Boundary
- `.idata` currently resolves `ExitProcess` from `kernel32.dll`; arbitrary multi-DLL import tables and `.data`-section-internal relocations remain future work.
