# M98 Complete Language Feature Inventory

**Audit Date:** 2026-12-03  
**Scope:** All `.ydv` compiler (`compiler/`), selfhost (`selfhost/`), standard library (`stdlib/`), native runtime (`internal/qadav_native/`), tooling (`tools/`), and example (`examples/`) modules.

## 1. Repository Module Counts (Observed)
- **`compiler/*.ydv`:** 6 files, 11,954 lines, 325 `process` definitions (`qyn_native.ydv` 8,072 lines/196 procs, `qyn_stage1_boot.ydv` 2,306/95, `qyn_regalloc.ydv` 709/11, `qyn_linker.ydv` 395/8, `qyn_ir.ydv` 389/10, `qyn_incremental.ydv` 83/5).
- **`stdlib/*.ydv`:** 16 files, 1,467 lines, 125 `process` definitions (`collections`, `concurrency`, `filesystem`, `io`, `iterator`, `linear_algebra`, `map`, `math`, `memory`, `option`, `result`, `set`, `statistics`, `string`, `time`, `vec`).
- **`selfhost/*.ydv`:** 6 core files (4,532 lines, 196 `process`es) + 10 test files in `selfhost/tests/`.
- **`internal/qadav_native/*.ydv`:** 62 files, 13,256 lines, 531 `process` definitions (runtime, quantum, tensor, crypto, emitters, patents).
- **`tools/qadav_build.ydv`:** 1 file, 259 lines, 6 `process`es.
- **`examples/*.ydv`:** 210 top-level `.ydv` files.

## 2. Feature-by-Feature Inventory

| Feature | Implementation | Functionality | Current Backend | Native Exec Status | Test Evidence | Remaining Limitations |
|---|---|---|---|---|---|---|
| Dual-notation syntax (`⦅⦆`/`()`, `⟦⟧`/`{}`, `↦`/`=`, `·`/`;`) | `compiler/qyn_native.ydv` (`qyn_lex`), `selfhost/lexer.ydv` | Full dual-notation Unicode + ASCII | Both (Unified IR & Legacy) | Verified | `test_m92`..`test_m98` | UTF-8 BOM handled; some exotic Unicode ops legacy-only |
| `int64` arithmetic, bitwise, comparisons | `_ir_be_expr_p`, `qyn_ir.ydv`, `qyn_regalloc.ydv` | Precedence climbing, `+ - * / & \| ^ << >> == != < > <= >=` | Unified IR (Default) + Legacy | Verified | `test_m94`..`test_m98` | `%` modulo not in legacy `qyn_parse_expr` |
| `float64` & `tensor<float64>[R,C]` | `qyn_native.ydv`, `internal/qadav_native/tensor.ydv` | IEEE-754 double, `@gpu gpu_matmul`, `stub_matmul` | **Legacy-Only** | Verified | `test_m91_tensor_matmul.ps1` (4/4) | Not lowered in Unified IR |
| String literals (`text`) & escapes | `_ir_be_expr_p` (`k==3`), `.rdata` | `\n \r \t \\ \" \0`, `LEA_RDATA` (`op=22`) | Unified IR (Default) + Legacy | Verified | `test_m97` TEST 1 (`outMatch=True`) | Max `.rdata` buffer `65,536` B in IR backend |
| `emit` / `say` console I/O | `_ir_be_block`, `__rt_say_cstr`, `__rt_say_i64` | `GetStdHandle`/`WriteFile` IAT output | Unified IR (Default) + Legacy | Verified | `test_m97` TEST 1, `test_m98` TEST 1–2 | `emit` is native keyword; `say` is IR alias |
| `process` calls, forward calls, recursion | `qyn_preregister_fns`, `ir_codegen_x64_fn` | 6-arg Win64 ABI in IR; 0..100+ args in legacy | Both (Unified IR 6-arg; Legacy N-arg) | Verified | `test_m95`, `test_m96`, `test_arbitrary_arity` | IR backend capped at 6 args per call |
| `when`/`otherwise`, `cycle`, `break`, `continue` | `_ir_be_block`, `qyn_regalloc.ydv` | Nested branches & loops, loop-aware regalloc | Unified IR (Default) + Legacy | Verified | `test_m96` (`passed=6`) | — |
| `for i in a..b` & `for x in arr` | `_ir_be_block` (M98), `qyn_native.ydv` | Range & collection loops with `break`/`continue` | Unified IR (Default, **NEW M98**) + Legacy | Verified | `test_m98_for_in_parity.ps1` (3/3) | — |
| `array<T>`, `arr_len`, `a[i]`, `a[i]=v` | `_ir_be_expr_p`, `__rt_bounds_trap` | `VirtualAlloc` heap, OOB trap `ExitProcess(99)` | Unified IR (Default) + Legacy | Verified | `test_m97` TEST 2–3 | No automatic arena free on scope exit |
| `record` types, `record_init`, `p.f`, `p.f=v` | `qyn_ir_backend_compile_to_pe` | Layout pre-scan, field read/write, missing-field err | Unified IR (Default) + Legacy | Verified | `test_m97` TEST 4–5 | Nested `a.b.c = v` assignment not lowered in IR |
| `variant` & exhaustive `match` | `qyn_native.ydv`, `selfhost/parser.ydv` | Tagged union, `code=21/22` exhaustiveness | **Legacy-Only** | Verified | `test_m92_language.ps1` | Not lowered in Unified IR |
| Generics `<T>` + `numeric`/`comparable` | `qyn_native.ydv` | Compile-time monomorphization | **Legacy-Only** | Verified | `test_m92_language.ps1` | Not lowered in Unified IR |
| `const`, `move`, borrow-lock | `qyn_native.ydv` (`code=16,17,19`) | Immutability, move tracking, alias check | **Legacy-Only** (semantics) | Verified | `test_p13_compiler_safety`, `test_m90` | Unified IR lacks full borrow/const checker |
| Modules (`import`, `import as`) | `qyn_load_mod_dfs` | DFS resolution, cycle `code=11`, BOM skip | Pre-lexed (works with IR & Legacy) | Verified | `test_m90_modules.ps1` (10/10) | Transitive imports with `float64` trigger legacy |
| `declare` FFI & `--dll` (`export process`) | `qyn_native.ydv`, `qyn_emit_pe_exports` | 48 Win64 DLL imports, `.edata` DLL export | **Legacy-Only** | Verified | `test_p16_ecosystem`, `test_m92` | Not in Unified IR / COFF linker |
| Standard Library (`stdlib/*.ydv`, 16 modules) | `stdlib/*.ydv` | Math, string, collections, vec/map/set, FS, time, concurrency | Legacy-dependent (`float64`/`declare`/`<T>`) | Verified | `test_m92`, `test_m90_modules`, `test_native_collections` | Needs Unified IR `float64`/generics/`declare` parity |
| Patent syntax (`recall_token`, `agke_*`, `pcc_*`) | `qyn_native.ydv`, `internal/qadav_native/` | Native runtime for `#14`, `#17`, `#25` | **Legacy-Only** | Verified | `test_m90_agke`, `test_m90_cb_srcpp`, `test_m90_pcc` | Intentionally gated from IR (`_qyn_is_ir_compatible`) |
| Cross-OS emitters (`elf_emitter`, `macho_emitter`) | `internal/qadav_native/` | Header byte templates | **Stub / Prototype** | Not Verified | Audited in `QADAV_COMPLETE_FORENSIC_AUDIT_REPORT` | Windows PE32+ is the only production target |
| LSP (`internal/qadav_native/lsp.ydv`) | `internal/qadav_native/lsp.ydv` | Internal LSP prototype | **Prototype** | Not Integrated | Code present (6,588 B) | Not wired to `ide/vscode-qadav` |
