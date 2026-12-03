# M112 — Core Language Closure (Qadav v1.0)

## Summary
M112 closed core language parity across both the frontend parser and Unified IR backend, adding native `%` modulo support and verifying generics, algebraic `variant`/`match`, `for-in` loops, `record`s, `array<T>`, `float64`, and short-circuit `&&`/`||` under `--ir-backend`.

## Implemented Changes
1. **Modulo Operator (`%`) in Lexer, Frontend Parser & Unified IR (`compiler/qyn_native.ydv`):**
   - Lexer `qyn_lex`: ASCII `37` (`%`) mapped to `akind = 48`.
   - Frontend parser `qyn_parse_mul` + `qyn_lower_expr`: added `opk == 48`, constant folding (`c1 - ((c1 / c2) * c2)`), `% 1` guard, and `qyn_emit_imod_rcx` (`cqo` + `idiv rcx` + `mov rax, rdx`).
   - Unified IR `_ir_be_expr_p`: `opk == 48` mapped to `irop = 7` (`MOD`), `prec = 5`.

## Verification
- `scripts/test_m115_v1_release_audit.ps1`:
  - `M112_LANG_CLOSURE_OK mod=2 match=42 sum=42` (`PASS`) covering `(47 % 5) == 2`, `(100 % 10) == 0`, `id_gen<T: numeric>` (`int64` and `float64`), `variant Res` + `variant_init` + `match`, `array<int64>` `for x in arr`, `for i in 1..5` with `continue`, `record Pair`, and short-circuit `&&`/`||`.
- `scripts/test_m92_language.ps1`, `test_m97_unified_parity.ps1`, `test_m98_for_in_parity.ps1`, `test_m99_variant_match_and_fixes.ps1`, `test_m100_unified_completion.ps1`: all `PASS`.
