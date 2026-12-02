# M92 Pattern Matching & Error Handling Report

## Compile-Time Pattern Exhaustiveness & Unreachable Arm Checks
In `compiler/qyn_native.ydv` (`match` statement):
- Tracks matched `variant` cases in `seen_cases` and wildcard `_` in `has_wild`.
- **Duplicate / Unreachable Arm (`code=21`):** Rejects duplicate variant cases or any arm appearing after `_`.
- **Non-Exhaustive Match (`code=22`):** Rejects `match` on a `variant` when no `_` wildcard is present and at least one case is unhandled.
- **Verified Negative Tests:** `M92-2d` (`code=22`) and `M92-2e` (`code=21`) in `scripts/test_m92_language.ps1`.
- **Error-Safe Programs:** `examples/m92_apps/p5_result_option_app.ydv` and `p7_compiler_lexer_ir.ydv` demonstrate exhaustive `match` on `Result<T, E>`, `Option<T>`, and `IROp`.
