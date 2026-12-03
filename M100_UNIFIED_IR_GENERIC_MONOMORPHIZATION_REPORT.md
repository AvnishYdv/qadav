# M100 Unified IR Generic Monomorphization Report

**Status:** Implemented & Verified for generic `process` functions (including inference, `numeric`/`comparable` bounds, generic-calling-generic, duplicate specialization prevention, and `int64`/`float64`/`text`). Generic `record<T>` and `variant<T>` remain **Legacy-Only** (routed cleanly by `_qyn_is_ir_compatible`).

## 1. Architecture (`compiler/qyn_native.ydv`)
- **Zero Textual Substitution:** Operates on typed IR specialization tables (`gtab` at `mem + 29200`, `tbind` at `mem + 29100`).
- **Helpers:** `_ir_be_lookup_tbind`, `_ir_be_find_gen`, `_ir_be_check_bnd` (`numeric`: `int64`/`float64`; `comparable`: `int64`/`float64`/`text`), `_ir_be_spec_fn` (arity check `code=5`, bound check `code=10`, dedup in `spec_buf`, recursion cap `< 64` specializations).
- **Disambiguation Fix:** `_ir_be_expr_p` checks `_ir_be_find_gen` before treating `<` (`k == 36`) as a generic call so `r < 11.6` is always parsed as a comparison.

## 2. Verification (`scripts/test_m100_unified_completion.ps1`)
- **TEST 1:** `identity<int64>(10)`, inferred `identity(12)`, `identity<text>("GEN-OK")`, `wrap_add<int64>(8, 12)`, `wrap_add<float64>(1.5, 2.5)` -> `b=(0,0) exit=(42,42) outMatch=True` (`[IR-BACKEND]`).
- **TEST 2:** `id<int64, text>(1)` -> `rc=5`; `add_n<text>("a","b")` -> `rc=10`.
