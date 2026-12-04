# M118 Phase 1 — Unified IR Language Parity Report

**Status:** **IMPLEMENTED, COMPILED, RUNTIME VERIFIED (`5/5 PASS`, zero legacy fallback)**  
**Compiler:** `bin/qyn_native.exe --ir-backend` (`SHA256=1F50826ECB5341663F6F9DCC76416B715F28DF2D80AC734D2EAB51B4E2629B37`, `1,189,376` bytes, `[IR-BACKEND] fns=250`)

---

## 1. Implementation Summary (`compiler/qyn_native.ydv`)

- **Pass 1 Template Metadata (`record` & `variant`):** Parses optional `<T0[, T1]>` type parameters and `numeric`/`comparable` bounds into `recs_buf` (`+16..+59`) and `gtab_i+32` (`vgen_buf`).
- **On-Demand Monomorphization Helpers:**
  - `_ir_be_parse_targs(st, pos_lt, out_buf)`: Parses `<T0[, T1]>` type arguments via `_ir_be_parse_ty`.
  - `_ir_be_inst_rec(st, rid, t0, t1, nt)`: Enforces arity (`code=5`) and bounds (`code=10`), caches concrete instantiations, binds `tbind`, and re-parses field types (`float64`, `int64`, `text`, `array<T>`, nested records).
  - `_ir_be_inst_var(st, vid, t0, t1, nt)`: Same for generic `variant<T>`, binding payload types into `fbuf_s`.
  - `_ir_be_find_vcase_for(st, vid, tok_idx)`: Scopes case lookup to the instantiated `vid` in `variant_init` and `match`.
- **Removed `code=24` Gate:** Removed `when (k == 18 || k == 60) && tok(ti+2) == 36 { yield 0; }` from `_qyn_is_ir_compatible`.

---

## 2. Verification Evidence (`scripts/test_m118_generics_parity.ps1` — `EXIT 0`)

| Test | Classification | Result |
|---|---|---|
| `GEN_01_Record_MultiType` (`Box<int64>`, `Box<float64>`, `Box<text>`, `Box<array<float64>>`, fn arg) | **RUNTIME VERIFIED** | **PASS** (`rc=0`, `GEN_01_OK`) |
| `GEN_02_Pair_And_Nested` (`Pair<int64, float64>`, `Box<Box<int64> >`) | **RUNTIME VERIFIED** | **PASS** (`rc=0`, `GEN_02_OK`) |
| `GEN_03_Variant_Match` (`Opt<int64>`, `Opt<float64>`, `Opt<int64>::None` + `match`) | **RUNTIME VERIFIED** | **PASS** (`rc=0`, `GEN_03_OK`) |
| `GEN_04_Neg_Arity` (`Box<int64, float64>`) | **RUNTIME VERIFIED (Negative)** | **PASS** (rejected `rc=5`) |
| `GEN_05_Neg_NumericBound` (`NumBox<text>` on `T: numeric`) | **RUNTIME VERIFIED (Negative)** | **PASS** (rejected `rc=10`) |

---

## 3. Honest Remaining Edge Limitations (`PARTIAL`)
1. Nested generics without whitespace (`Box<Box<int64>>` where the lexer produces `>>` `tok_kind=46`) fail `ir_verify` (`rc=23`); `Box<Box<int64> >` passes cleanly.
2. Single-statement match arms without `{}` braces (as in `stdlib/option.ydv` `opt_unwrap_or`) remain unsupported in `--ir-backend` (braced match arms work).
