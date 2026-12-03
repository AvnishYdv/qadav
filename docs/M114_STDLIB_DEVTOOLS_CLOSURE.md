# M114 — Standard Library & Developer Tools Closure (Qadav v1.0)

## Summary
M114 verified that all 4 Qadav developer tools compile directly via `--ir-backend` (no legacy fallback) and execute cleanly, alongside Unified IR stdlib imports (`collections_rt`, `automem`, `memory`, `sha3`, `json`, `csv`).

## Verified Developer Tools (`--ir-backend` -> `bin/`)
1. `tools/qyn_cli.ydv` -> `bin/qyn_cli.exe` (`[IR-BACKEND]`, smoke `rc=1` on missing `<file.ydv>`)
2. `tools/qadav_lsp.ydv` -> `bin/qadav_lsp.exe` (`[IR-BACKEND]`)
3. `tools/qadav_dbg.ydv` -> `bin/qadav_dbg.exe` (`[IR-BACKEND]`, smoke `rc=1` printing `Usage: qadav_dbg <src.ydv> <target.exe>`)
4. `tools/qpk_cli.ydv` -> `bin/qpk.exe` (`[IR-BACKEND]`, smoke `rc=1`)

## Verification
- `scripts/test_m115_v1_release_audit.ps1`:
  - `TOOLS_IR_BUILT=4/4 (qyn_cli, qadav_lsp, qadav_dbg, qpk) | CLI_SMOKE=OK` (`PASS`)
  - `M114_STDLIB_CLOSURE_OK stack=42 queue=42` (`PASS`)
- `scripts/test_m103_ecosystem.ps1` and `scripts/test_m102_runtime_and_stdlib.ps1`: `PASS`.
