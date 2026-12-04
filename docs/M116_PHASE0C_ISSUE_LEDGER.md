# QADAV M116 — PHASE 0C COMPILER & LANGUAGE ISSUE LEDGER (TYPE SYSTEM & SEMANTICS AUDIT)

**Owner:** Agent B (Type System & Semantics Lead)  
**Audit Target (Read-Only):** `compiler/qyn_native.ydv` (`8,924` lines), `docs/QADAV_LANGUAGE_SPEC.md` (v2.1), `docs/PROGRESS_LEDGER.md`, `docs/M116_PHASE0A_FORENSIC_REPORT.md`  
**Status:** Reconciled for M116 Phase 0C (no `.ydv` files modified)

---

## 1. Executive Summary & Fixed Denominator

This ledger establishes a **fixed 24-gate software-solvable denominator** for Qadav's compiler and language semantics, derived directly from `docs/QADAV_LANGUAGE_SPEC.md` (§1–§5, §9) and `docs/PROGRESS_LEDGER.md` (M92–M116). Hardware/OS-blocked cross-platform targets are tracked **separately** under `BLOCKED BY HARDWARE` so they never distort software-solvable progress.

| Classification | Count | Share of 24-Gate Denominator | Notes |
|---|---:|---:|---|
| **IMPLEMENTED AND VERIFIED** | **21** | **87.50%** | Verified on default Unified IR (`--ir-backend`) + 3-stage bootstrap |
| **PARTIAL** | **3** | **12.50%** | Working on legacy emitter or partially checked; Unified IR / strict semantic gaps remain |
| **BLOCKED BY HARDWARE** | **2** *(separate)* | *Excluded from software denominator* | Linux ELF64 (`WSL_RC=50`) and macOS Mach-O 64 (no Apple host) |

*(Note: `M116_PHASE0A_FORENSIC_REPORT.md` reports `22.5 / 24 = 93.75%` on the 24-criterion gate with partial credit; this Phase 0C ledger strictly separates whole-gate `IMPLEMENTED AND VERIFIED` (`21/24`) from `PARTIAL` (`3/24`) and enumerates the exact line-level defects in `compiler/qyn_native.ydv`.)*

---

## 2. Fixed 24-Gate Software-Solvable Acceptance Matrix

### A. IMPLEMENTED AND VERIFIED (21 / 24)

| Gate ID | Acceptance Gate (`QADAV_LANGUAGE_SPEC.md` / `PROGRESS_LEDGER.md`) | Implementation Evidence (`compiler/qyn_native.ydv`) | Verification Status |
|---|---|---|---|
| `CL-01` | UTF-8 + Dual-Notation Lexer (`⦅⦆`/`()`, `⟦⟧`/`{}`, `↦`, `←`, `→`, `⟹`, `·`/`;`, BOM) | `ctx_classify_kw` (`L1099-1337`), `qyn_lex` (`L1343+`) | **IMPLEMENTED AND VERIFIED** (`M116-5` fuzz 10/10, bootstrap) |
| `CL-02` | Operator Precedence & Short-Circuit `&&`/`∨` and `\|\|`/`∧` | `qyn_parse_or`/`and`/`cmp`/`add`/`mul` (`L3991-4399`), `_ir_be_expr_p` (`L7386+`) | **IMPLEMENTED AND VERIFIED** (M109, M112, `--ir-backend`) |
| `CL-03` | `int64` Two's-Complement Arithmetic, `%` Modulo, `INT64_MIN % -1 == 0`, `/ 0` `#DE` | `qyn_emit_idiv_rcx`/`imod_rcx` (`L368-387`), IR `MOD` op `7` | **IMPLEMENTED AND VERIFIED** (M112, `0xC0000094` guard) |
| `CL-04` | `float64` IEEE-754 & `I2F`/`F2I` (`CVTSI2SD`/`CVTTSD2SI`, `UCOMISD`+`SETNP` NaN) | `qyn_parse_float_bits` (`L6195`), `_ir_be_block` (`L8065-8074`, `L8095-8104`) | **IMPLEMENTED AND VERIFIED** (M100, M104, `--ir-backend`) |
| `CL-05` | `text` Literals, Length, Equality, Concat, Slice (`LEA_RDATA` + `.rdata`) | `qyn_emit_str_*_stub` (`L6314-6489`), `_ir_be_expr_p` | **IMPLEMENTED AND VERIFIED** (M97, M114, `--ir-backend`) |
| `CL-06` | `array<T>` Heap Layout, Literal Inference, `a[i]` Read Bounds Trap `ExitProcess(99)` | `qyn_parse_type_id` (`L2812-2836`), `_ir_be_expr_p` (`L7726-7753`) | **IMPLEMENTED AND VERIFIED** (M97, M112; write bounds gap in `DEF-08`) |
| `CL-07` | Non-Generic `record` Declaration, `record_init`, Field Read/Write | `qyn_parse_record` (`L2987-3025`), `_ir_be_expr_p` (`L7479-7507`), `_ir_be_block` (`L8107-8119`) | **IMPLEMENTED AND VERIFIED** (M97; `float64` store bug in `DEF-06`) |
| `CL-08` | Non-Generic `variant`, `variant_init`, `match` Dispatch (0/1/2-arg + `_`) | `qyn_parse_variant` (`L3122-3160`), `_ir_be_expr_p` (`L7508-7545`), `_ir_be_block` (`L7960-8038`) | **IMPLEMENTED AND VERIFIED** (M99, M112; `float64`/arity gaps in `DEF-03, DEF-06`) |
| `CL-09` | `match` Exhaustiveness (`code=22`) & Duplicate/Trailing Wildcard (`code=21`) | `qyn_parse_stmt` (`L5488-5517`, `L5593-5603`) | **IMPLEMENTED AND VERIFIED** (M92, M99; type-range bug in `DEF-03`) |
| `CL-10` | Monomorphized Generic `process<T>` with `: numeric` / `: comparable` Bounds | `qyn_parse_gen_call` (`L2638-2786`), `_ir_be_spec_fn` (`L7296-7342`) | **IMPLEMENTED AND VERIFIED** (M92, M100, M112; gaps in `DEF-01, DEF-02, DEF-10`) |
| `CL-11` | `const` Immutability Enforcement (`code=17`) | `qyn_parse_unary` (`L3854`), `qyn_parse_stmt` (`L5293`) | **IMPLEMENTED AND VERIFIED** (M89, M90) |
| `CL-12` | `move` Ownership & Use-After-Move / Double-Move (`code=16`) | Front-end symbol tracker (`L1731`) | **IMPLEMENTED AND VERIFIED** (M88-P13, M90) |
| `CL-13` | Borrow-Lock Enforcement (`code=19`) on `for-in` & Cross-Function Borrows | `qyn_parse_expr` (`L3673`, `L3682`) | **IMPLEMENTED AND VERIFIED** (M89, M93) |
| `CL-14` | Scope Safety (`code=4`) & Stack Frame `1 MiB` Fail-Stop (`-2`) | Symbol lookup (`L1741`), `qyn_regalloc.ydv` frame guard | **IMPLEMENTED AND VERIFIED** (M96) |
| `CL-15` | Control Flow: `when`/`otherwise`, `cycle`, `for i in a..b`, `for x in arr`, `break`/`continue` | `qyn_parse_for_stmt` (`L4913`), `_ir_be_block` (`L7862-7959`) | **IMPLEMENTED AND VERIFIED** (M98, M100; `f64` `for-in` bug in `DEF-07`) |
| `CL-16` | Arbitrary Function Call Arguments (`>= 20` args, Win64 stack staging) | `qyn_regalloc.ydv` dynamic `arg_stage_off`, `1024`-B `avs` stride | **IMPLEMENTED AND VERIFIED** (`M116-1` `sum22=253`) |
| `CL-17` | Module Resolution (`import` search paths, `-I`, BOM skip, cycle detection `code=11`, missing `code=12`) | `qyn_mod_try_open_ex` (`L6613-6672`), `qyn_load_mod_dfs` (`L6730-6783`) | **IMPLEMENTED AND VERIFIED** (M90, M92; flat-merge limits in `DEF-11`) |
| `CL-18` | Win32 FFI (`declare`) & 19-Import `KERNEL32.dll` `.idata` + `fn_addr` / `atomic_add64` / `atomic_cas64` / `cpu_pause` | `_qyn_is_ir_compatible` (`L8160-8169`), `_ir_be_expr_p` (`L7655-7665`) | **IMPLEMENTED AND VERIFIED** (M111, M113, `M116-2a/2b`) |
| `CL-19` | PE32+ EXE, `--dll` `.edata` Export Directory & Multi-Object COFF Linking | `qyn_emit_pe_exports` (`L7023`), `qyn_linker.ydv`, `qyn_ir_backend_compile_to_pe` (`L8186+`) | **IMPLEMENTED AND VERIFIED** (M94, M110) |
| `CL-20` | AI-Native IR (`op=25..28`), `ir_verify` (`code=23`), `ir_ai_fuse`, VEX AVX2 (`op=29..30`), Intent/Tensor/Lifetime Passes | `compiler/qyn_ir.ydv`, `compiler/qyn_regalloc.ydv` | **IMPLEMENTED AND VERIFIED** (M104, M105, M108, `M116-1`) |
| `CL-21` | 3-Generation Unified IR Self-Hosting (`Stage0 == Stage1 == Stage2 == Stage3`) | `scripts/bootstrap.ps1`, `qyn_native.ydv` (`fns=245`) | **IMPLEMENTED AND VERIFIED** (M116 Phase 0A `AA3EA4CB...`) |

---

### B. PARTIAL (3 / 24)

| Gate ID | Acceptance Gate | Current Behavior & Evidence | Remaining Software Gap |
|---|---|---|---|
| `CL-22` | **Generic `record<T>` and `variant<T>` (`Vec<T>`, `Map<K,V>`, `Set<T>`)** | Legacy emitter compiles & runs `M116-3b` (`qyn_parse_record` `L2992-3021`, `qyn_parse_variant` `L3127-3156`). `_qyn_is_ir_compatible` (`L8153`) rejects `<` after `record`/`variant`. | Returns `rc=24` under `--ir-backend`; `_ir_be_parse_ty` (`L7344-7370`) has no generic record/variant monomorphization. |
| `CL-23` | **Distinct `logic` (`affirm`/`deny`) Type Checking & Unified IR Lowering** | Front-end `qyn_parse_type_id` (`L2790`) aliases `logic` (`64`) to `int64` (`1`). `_qyn_is_ir_compatible` (`L8152`) rejects `affirm` (`65`)/`deny` (`66`). | Legacy-only (`rc=24` under `--ir-backend`, affecting `stdlib/string.ydv`); no distinct boolean type-mismatch error (`int64` accepted where `logic` expected). |
| `CL-24` | **Diagnostic Completeness & Accuracy (`code=1..32`)** | `ctx_set_err` (`L1007`) + `qyn_write_diag` (`L6844-6905`) emit codes `1..13, 15..24`. | Only `code=2` and `code=4` have descriptive messages; `3, 5..24` emit generic `"Compiler Error (code=NN)"`; `11, 12` omit location; `code=24` at `L8906` skips `qyn_write_diag`; `14, 25..32` unused. |

---

### C. BLOCKED BY HARDWARE (2 — Excluded from Software Denominator)

| Gate ID | Target / Feature | Evidence | Hardware / OS Blocker |
|---|---|---|---|
| `HW-01` | **Linux x86-64 `ELF64` Execution (`elf_emitter.ydv`)** | Structurally valid `ET_EXEC` container emitter (`M103`) | Host `WSL_RC=50`; no native Linux execution environment on Windows host; `qyn_regalloc.ydv` targets Win64 ABI only. |
| `HW-02` | **macOS `Mach-O 64` Execution (`macho_emitter.ydv`)** | Structurally valid `MH_EXECUTE` container emitter (`M103`) | No Apple/macOS hardware available for verification. |

---

## 3. Concrete Type-System & Semantic Defects in `compiler/qyn_native.ydv`

All line numbers below were directly inspected in `compiler/qyn_native.ydv` (read-only).

| Defect ID | Severity | Location (`compiler/qyn_native.ydv`) | Description & Root Cause |
|---|---|---|---|
| `DEF-01` | **High** | `L2700-2705` (`qyn_parse_gen_call`), `L2642` | **Generic type-argument inference OOB on `array<T>` parameters:** `when has_ta == 0 and pty_t >= 50000` assumes `pty_t` is a bare type param (`50000 + gpi`). However, `qyn_parse_type_id` (`L2834`) encodes `array<T>` as `40000 + ety = 90000 + gpi`. Thus `gi_inf = pty_t - 50000 = 40000 + gpi`, indexing out-of-bounds past the 32-byte `ta_tys` buffer (`L2642`) instead of unwrapping `array<T>` or rejecting. |
| `DEF-02` | **Medium** | `L2713-2719` (`qyn_parse_gen_call`) | **Incomplete parameter type check on explicit generic calls:** When `has_ta == 1` and `pty_t < 50000`, checks `text` (`2`), `float64` (`3`), and `>= 10000` vs `>= 10000`, but does not reject passing a `record`/`variant`/`array` (`>= 10000`) to an `int64` (`1`) parameter or vice versa. |
| `DEF-03` | **High** | `L5501, L5507, L5593`, `L5541-5565` (`qyn_parse_stmt`) | **`match` subject type range `>= 20000` collides with `array<T>` (`40000+`) and type params (`50000+`):** Variant IDs occupy `20000..39999`, but `subj_ty >= 20000` lacks `< 40000`, treating `array<T>` as a variant ID and reading out-of-bounds from `1048576 + vid * 32`. Additionally, non-variant `match` (`subj_ty < 20000`) skips exhaustiveness (`code=22`) when `has_wild == 0`, and pattern binding count `bi` (`L5541-5565`) is not checked against case field count `fcnt`. |
| `DEF-04` | **Medium** | `L2790` (`qyn_parse_type_id`), `L8152` (`_qyn_is_ir_compatible`), `L7344-7370`, `L8040-8055` | **`logic` aliased to `int64` & unsupported in Unified IR:** Front-end maps `logic` (`64`) to `1` (`int64`), disabling boolean/integer type separation. Unified IR compatibility gate rejects `affirm` (`65`)/`deny` (`66`) (`rc=24`), and `_ir_be_parse_ty` / `_ir_be_block` have no `logic` (`64`) handling. |
| `DEF-05` | **High** | `L8153` (`_qyn_is_ir_compatible`), `L7344-7370` (`_ir_be_parse_ty`) | **Generic `record<T>` and `variant<T>` gated out of Unified IR:** `_qyn_is_ir_compatible` returns `0` whenever `record`/`variant` is followed by `<` (`tok_kind == 36`), causing `--ir-backend` to fail with `rc=24` on `Vec<T>`, `Map<K,V>`, `Set<T>`. |
| `DEF-06` | **High** | `L7500` (`record_init`), `L7539` (`variant_init`), `L8118` (`p.f = val`) | **Unified IR hardcodes `int64` (`1`) in `STORE` (`op=16`) for record/variant fields:** `_ir_be_expr_p` and `_ir_be_block` emit `ir_emit(m, 16, 1, ...)` even when the stored field or variant payload is `float64` (`2`) or pointer (`3`), risking wrong register-class stores for `float64` fields. |
| `DEF-07` | **Medium** | `L7932-7933` (`_ir_be_block`) | **Unified IR `for x in arr` omits `float64` (`2`) element type:** `f_irty` is initialized to `1` and only updated for `f_ety >= 3` (`f_irty = 3`), omitting `when f_ety == 2 { f_irty = 2 }`. |
| `DEF-08` | **Medium** | `L8120-8132` (`_ir_be_block`) | **Unified IR `arr[i] = val` lacks runtime bounds check:** Unlike array reads (`L7726-7743`), array element writes in `_ir_be_block` emit no `< 0` or `< len` check before storing, bypassing the `ExitProcess(99)` bounds-safety guarantee. |
| `DEF-09` | **Low** | `L7754` (`_ir_be_expr_p`) | **Unified IR `.field` access permits `variant` type IDs:** Guard checks `lty >= 10000 and lty < 40000` instead of `lty < 20000`, allowing `.field` on a `variant` (`20000..39999`) to index into `rbuf`. |
| `DEF-10` | **Medium** | `L7296-7342` (`_ir_be_spec_fn`), `L7679` (`_ir_be_expr_p`) | **Unified IR generics narrower than front-end:** `_ir_be_spec_fn` supports at most 2 type params (`t0, t1`), inferred calls hardcode `nt=1` (`L7679`), and specialization cache caps at `64` (`L7319`) vs `4` params / `256` specializations in the front-end (`L2398, L2613`). |
| `DEF-11` | **Medium** | `L6692-6783` (`qyn_append_norm_src`, `qyn_load_mod_dfs`), `L8723-8724` | **Flat module concatenation & missing capacity checks:** `qyn_load_mod_dfs` strips `module`/`import` lines and concatenates all sources into a 1 MB `mbuf` without namespace isolation, without bounds checks on `mctx` (max 126 modules in `4,096` B) or `mbuf` (`1 MB`), and stops module name scanning at non-alpha/digit chars (`L6739`, blocking `/` subpaths without `-I`). |
| `DEF-12` | **Low** | `L6844-6905` (`qyn_write_diag`), `L8906` | **Sparse diagnostic text & silent `code=24`:** Only `code=2` and `code=4` have descriptive messages; `11, 12` omit file/line; `L8906` returns `24` without calling `qyn_write_diag`; codes `14, 25..32` are unallocated in `qyn_native.ydv`. |

---

## 4. Recommended Post-Merge Priority Order (for Coordinator)

1. **Close `CL-22` (`DEF-05`) & `CL-23` (`DEF-04`):** Add generic `record<T>`/`variant<T>` instantiation and `logic` (`64`/`65`/`66`) lowering to `_ir_be_parse_ty` / `_ir_be_block` / `_qyn_is_ir_compatible` so `Vec<T>`, `Map<K,V>`, `Set<T>`, and `stdlib/string.ydv` compile under `--ir-backend` without `rc=24`.
2. **Fix Type-Safety & IR Correctness Defects (`DEF-01`, `DEF-03`, `DEF-06`, `DEF-07`, `DEF-08`, `DEF-09`):** Fix the `array<T>` generic inference OOB (`L2700`), `match` `subj_ty < 40000` guard (`L5501, L5593`), `float64` `STORE` IR type (`L7500, L7539, L8118`) and `for-in` (`L7932`), and `arr[i] = val` bounds check (`L8120`).
3. **Harden Module & Diagnostics (`DEF-11`, `DEF-12`):** Add `mctx`/`mbuf` bounds checks and descriptive diagnostic strings for `code=3..24`.
