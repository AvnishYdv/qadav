# M119-A — Nested Generic `>>` / `>>>` Syntax Closure Report

**Date:** 2026-12-04  
**Milestone:** M119 (`M119-A`)  
**Status:** **CLOSED & VERIFIED**

## 1. Root Cause Reproduced Before Edit

Before editing `compiler/qyn_native.ydv`:
- Reproducer `TMP/m119_repro/repro_a.ydv` (`Box<Box<int64>>`) failed compilation (`REPRO_A_RC=23`).
- In the lexer (`compiler/qyn_native.ydv` line 1603), `'>>'` is assigned token kind `47` (`46` is `'<<'`).
- In `_ir_be_parse_targs` (`compiler/qyn_native.ydv` lines 7367, 7375), the Unified IR backend checked token kind `46` (`'<<'`) instead of `47` (`'>>'`), preventing `st+256` (`0`/`1`) from splitting `'>>'` into two closing `'>'` tokens.

## 2. Minimal Surgical Fix

In `compiler/qyn_native.ydv`:
- Updated `_ir_be_parse_targs` loop termination and closing-token split check from `46` to `47`.
- Preserved `st+256` (`0` -> `1` on first closing `'>'` of `'>>'`, `1` -> `0` and advancing `cur` on second closing `'>'`).
- Supports 2-level (`>>`), 3-level (`>>>` = `47` + `37`), and deeper nested generics without altering normal right-shift `>>` expressions.

## 3. Verification Evidence

- 3-Stage Bootstrap (`scripts/bootstrap.ps1`): `Stage1==Stage2==Stage3=True`, `SHA256=AECA1599BF0E6270C1583EB4B19E12A78DD92E1A8A7DEFCE4A60BEDC7D0816EF`, `1,190,912` bytes, `[IR-BACKEND] fns=250`.
- `scripts/test_m119_parity.ps1`:
  - `M119_A_Nested2_BoxBoxInt` (`Box<Box<int64>>`): `PASS (rc=0)`
  - `M119_A_Nested3_BoxBoxBoxInt` (`Box<Box<Box<int64>>>`): `PASS (rc=0)`
  - `M119_A_Nested_PairInBox` (`Box<Pair<int64, float64>>`): `PASS (rc=0)`
  - `M119_A_RightShift_Preserved` (`u.val >> 2 == 16`, `128 >> 3 == 16`): `PASS (rc=0)`
  - `M119_NEG_Generic_Arity_Mismatch` (`Pair<int64>`): `PASS (rejected rc=5)`
