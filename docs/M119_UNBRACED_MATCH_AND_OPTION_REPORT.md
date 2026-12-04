# M119-B — Unbraced Single-Statement `match` Arms & `stdlib/option.ydv` Parity Report

**Date:** 2026-12-04  
**Milestone:** M119 (`M119-B`)  
**Status:** **CLOSED & VERIFIED**

## 1. Root Cause Reproduced Before Edit

Before editing `compiler/qyn_native.ydv`:
- `stdlib/option.ydv` defines `Option<T>`, `opt_is_some<T>`, `opt_is_none<T>`, and `opt_unwrap_or<T>` using unbraced `match` arms:
  - `| Some(_) => yield 1;`
  - `| None => yield 0;`
  - `| Some(v) => yield v;`
- In `--ir-backend` (`compiler/qyn_native.ydv` lines 8350-8351 and 8396-8397), `match` arm lowering only skipped `{` (`tok_kind == 22`) if present and unconditionally called `_ir_be_block(st, m)`.
- Because `_ir_be_block` loops until `}` (`tok_kind == 23`), an unbraced arm consumed subsequent `| Case => ...` arms and the `match`'s closing `}`, desynchronizing the `match` loop and failing with `rc=8` (`unknown variant or case`).
- Note on `TMP/m119_repro/repro_b.ydv`: putting `import option;` on the same line as `process main()` caused `qyn_load_mod_dfs` (`L6786`) to strip the entire line as a module directive (`rc=13: missing main entry point`); with `import option;` on its own line (`repro_b_nl.ydv`), compilation failed with `rc=8` due to the unbraced `match` bug.

## 2. Minimal Surgical Fix

In `compiler/qyn_native.ydv`:
- Added `arm_mode` via `st+264` in `_ir_be_block(st, m)`:
  - Reads `arm_mode = ctx_get_u64(st, 264)` and immediately resets `st+264 = 0` before entering the statement loop so nested `{ ... }` blocks (`when`, `cycle`, `for`, braced `match`) behave normally.
  - When `arm_mode == 1`, stops before `|` (`tok_kind == 43`) or `}` (`tok_kind == 23`) without consuming either token.
- Updated both wildcard (`L8350`) and variant-case (`L8396`) `match` arm lowering in `--ir-backend` to set `st+264 = 0` after consuming `{` (`22`) or `st+264 = 1` when unbraced.

## 3. Verification Evidence

- `scripts/test_m119_parity.ps1`:
  - `M119_B_Unbraced_Match_Payload`: `PASS (rc=0)`
  - `M119_B_Unbraced_Match_Wildcard`: `PASS (rc=0)`
  - `M119_B_Braced_Match_Parity`: `PASS (rc=0)`
  - `M119_B_Stdlib_Option_Import` (`import option;` calling `opt_is_some`, `opt_is_none`, `opt_unwrap_or` on `Some(55)` and `None`): `PASS (rc=0)`
  - `M119_NEG_NonExhaustive_Match`: `PASS (rejected rc=22)`
