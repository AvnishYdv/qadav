# Qadav LSP & Debugger Audit (`tools/qadav_lsp.ydv`, `tools/qadav_dbg.ydv`)

## 1. Language Server Protocol (`tools/qadav_lsp.ydv` -> `bin/qadav_lsp.exe`, `115,200 B`, `0x8160`)

### Hardening Implemented (Stage 4 Commit `51520a4`)
- **Incremental Document Sync (`textDocumentSync: 2`):** Supports both full-text `didChange` and range-based incremental `"range"` splices cleanly.
- **UTF-16 Positions (`_lsp_pos_to_offset`, `_lsp_collect_sym_hits`):** Converts UTF-16 `character` coordinates (including surrogate pairs) to UTF-8 byte offsets accurately.
- **Unicode Delimiters & Block Comments (`_lsp_format_doc`, `_lsp_find_proc_span`):** Recognizes both ASCII `{`/`}` and Unicode `⟦`/`⟧` (`E2 9F A6` / `E2 9F A7`) while preserving `//` and `/* ... */` comments and string literals verbatim.
- **Workspace Isolation & `workspace/symbol`:** Expanded workspace to 32 slots (`0=free`, `1=open`, `2=closed_indexed`). Removed slot-0 fallback on closed/unopened URIs (`documentSymbol` returns `[]`), added `workspaceSymbolProvider: true` (`workspace/symbol`), and cleanly returns `-32000` if all 32 slots are active instead of overwriting slot 0.
- **Framing, Child Process & JSON Safety:** Safe JSON-escaped URIs (`_lsp_append_json_str`), `out` capacity `131,072 B` (capped at `129,000 B`), safe `>64KB` frame drain emitting `-32600` without crashing the server, multi-diagnostic (`<= 8`) error capture with `line`/`col`, and `TerminateProcess` timeout protection for hung child compiler checks.

### Verification Results
- `tests/test_ecosystem_closure_mission6.ydv` (`E2E_04`): `PASS` (diagnostics, `codeAction`, `didChange`, `formatting`, `rename`, `references`, `shutdown`).
- `tests/test_area_de_lsp_dbg.ydv`: `AREA_DE_LSP_DBG_PASS`, `RUN=0` (`textDocumentSync:2`, `workspaceSymbolProvider:true`, range edit `int64 x = 99;`, `/* } */` formatting, closed-doc empty `documentSymbol`, `workspace/symbol` match, unknown `-32601`, `65,000 B` drain `-32600` survival, `shutdown` `null`).

## 2. Native Win64 Hardware Debugger (`tools/qadav_dbg.ydv` -> `bin/qadav_dbg.exe`, `73,216 B`, `0x8160`)

### Hardening Implemented (Stage 4 Commit `51520a4`)
- **Dynamic PE `.text` Bounds (`_dbg_read_pe_text_bounds`):** Parses DOS/PE optional headers from child memory (`BaseOfCode`, `SizeOfCode`), eliminating hardcoded `4096` offsets across breakpoints, trap handlers, single-step, backtrace, and exceptions.
- **Safe Step-Over (`n`) & Step-Out (`finish`):** Tracks `step_start_rbp` for recursive functions and validates candidate `[RSP]` / `[RBP+64]` return addresses strictly against `[code_start, code_end)` and known `.qdbg` functions before setting internal `0xCC` breakpoints.
- **Breakpoint Management & Trap Re-Arm:** Added `bl`/`list`, `del <id>`/`d <id>`, and `clear` REPL commands with `0xCC` original-byte restoration; re-arms `__rt_bounds_trap` (`rearm_trap`) via TF when continuing past traps.
- **Expanded Symbol Capacity & Resource Cleanup:** Increased symbol/var buffers to `96 B` stride (`62`-char names vs `30`-char truncation), added `VirtualFree` across allocations and `FreeLibrary(k32)` at exit.

### Verification Results
- `tests/test_ecosystem_closure_mission6.ydv` (`E2E_05`): `PASS` (`.qdbg v2` symbols, INT3 breakpoint, `locals`, `p s`, `bt`, `exit=22`).
- `tests/test_area_de_lsp_dbg.ydv`: `AREA_DE_LSP_DBG_PASS`, `RUN=0` (`bl`, `del 1`, `46`-char `very_long_variable_name_for_symbol_test_abc = 4`, recursive `n` step-over `rec_fact(4)` cleanly stopping at `main line 9`, `bt`, `exit=25`).
