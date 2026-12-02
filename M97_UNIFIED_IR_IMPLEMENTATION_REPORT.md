# M97 Unified IR Implementation Report

**Milestone:** M97 — Unified IR Backend: Language-Parity Expansion & Legacy Emitter Retirement  
**Tested Commit:** `28d24c73374c9b93502d6b422f93159f4bf5e231`  
**Date & Environment:** 2026-12-02, Windows 10/11 x64  

## 1. Exact Files & Functions Changed
- `compiler/qyn_ir.ydv`:
  - `IRModule` / `ir_mod_new`: Added `rel_buf`, `rel_cnt`, `text_base` fields for COFF relocation tracking.
  - `ir_verify`: Added opcode `22` (`LEA_RDATA`), `CALL` `cflg == 3` (`CALL_IAT`), and `ADD(PTR, I64)` (`t1 == 3 && t2 == 1`).
  - `ir_optimize`: Added `s1 >= 0 && s2 >= 0` guard before `is_const[s2]` lookup (fixing `0xC0000005` on unary-imm `SHL` `s2 == -1`).
- `compiler/qyn_regalloc.ydv`:
  - `regalloc_run`: Added `bop == 20` (`BR_COND`) backward-edge live-range extension.
  - `ir_codegen_x64_fn`: Added opcode `22` (`LEA_RDATA` -> `48 8D 05 disp32` + `REL32`) and `op == 18, flg == 3` (`CALL_IAT` -> `FF 15 disp32` + `REL32`).
  - `pe_write_exe_ex`: Expanded `.idata` to import `ExitProcess` (`+64`), `GetStdHandle` (`+72`), `WriteFile` (`+80`), `VirtualAlloc` (`+88`).
- `compiler/qyn_linker.ydv`:
  - `coff_link_objects_raw`: Resolved `"GetStdHandle"`, `"WriteFile"`, and `"VirtualAlloc"` IAT RVAs alongside `"ExitProcess"`.
- `compiler/qyn_native.ydv`:
  - Lifted legacy PE `.text` ceiling from `524,800` B (`512 KB`) to `1,049,088` B (`1 MB`, total PE `1,055,232` B).
  - `_ir_be_expr_p`: Replaced right-associative binary parsing with precedence climbing (`*`/`/` > `+`/`-` > shifts/bitwise > comparisons), added string literals (`k == 3`, escape decoding into `.rdata`), array literals (`k == 51`), `record_init` (`k == 19`), `arr_len`, postfix `[idx]` with bounds check, and postfix `.field` (requiring `soff(px+1) == soff(px) + 1`).
  - `_ir_be_block`: Added `text`, `array<T>`, and `<Record>` variable declarations, `emit`/`say` statements, `p.field = val`, and `arr[idx] = val`.
  - `qyn_ir_backend_compile_to_pe`: Added record pre-scan (`recs_buf`, `recf_buf`), `__rt_bounds_trap`, `__rt_say_cstr`, `__rt_say_i64` IR runtime helpers, `.rdata` section emission, and 6-symbol COFF `.obj` emission.
  - `_qyn_is_ir_compatible`: Enabled strings, `emit`/`say`, `array<T>`, and `record` in Unified IR while keeping `variant`/`match`/AGKE/PCC patent keywords routed to legacy emitter.
