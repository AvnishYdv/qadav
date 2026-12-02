# M93 Linker Research Report

- **Existing Native Linker Components:**
  - `compiler/qyn_native.ydv`: Built-in internal call-patch resolver (`qyn_resolve_call_patches`), monomorphized call-patch resolver (`mono_patches`), IAT RVA binder, and PE32+ `.edata` export emitter (`qyn_emit_pe_exports`).
  - `internal/qadav_native/linker.ydv`: COFF AMD64 header validator (`linker_coff_validate`), section alignment (`linker_align_up`), and relocation loop (`linker_resolve_reloc_loop`).
  - `compiler/qyn_regalloc.ydv`: `pe_write_standalone_exe` resolves `ExitProcess` IAT RVA (`0x2040` / `8256`) directly via RIP-relative `[rip+disp32]`.
- **M94 Roadmap:** Full multi-`.obj` COFF archive static linking (`.lib` symbol index + COMDAT deduplication) when external `.obj` linking is needed.
