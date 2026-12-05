# Native Independence Closure — Phase 5 Dependency Matrix (Current HEAD)

**Date:** 2026-12-05  
**Scanned Scope:** All tracked files (`360` `.ydv`, `84` `.md`, `11` `.json`, `9` `.txt`, `1` `.bat`, `1` `.exe`, `1` `.yml`; `0` `.ps1`, `0` `.psm1`, `0` `.sh`, `0` `.h`, `0` `.obj`, `0` `.c`, `0` `.cpp`, `0` `.py`, `0` `.rs`, `0` `.go`, `0` `.cs`).

## Categorized Dependencies

1. **Compiler Build Dependencies:** Pure Qadav (`compiler/qyn_native.ydv`, `qyn_ir.ydv`, `qyn_regalloc.ydv`, `qyn_linker.ydv`, `qyn_incremental.ydv`). Zero Clang/LLVM/LLD/GCC/MSVC/Python/Go/Rust. *(Note: legacy `selfhost/codegen.ydv` still contains old `emit-llvm` code but is NOT part of `compiler/qyn_native.ydv`.)*
2. **Runtime Dependencies:** Pure Qadav (`stdlib/*.ydv`) + **Windows x64 OS APIs** via PE32+ IAT (`KERNEL32.dll`, `WS2_32.dll`, `SECUR32.dll`, `CRYPT32.dll`). OS APIs are explicitly classified as Operating System Interfaces, not external compiler dependencies.
3. **Bootstrap Dependencies:** `bootstrap/stage0/qyn_stage0_seed.exe` (`1,155,584 B`, `SHA256=99F36A5A1189822ECBFDA6F3320FC35CBB85886D1BE9C073D1FD43D67F00BE36`) — **checked-in precompiled Win64 PE32+ seed binary** (required for initial clean checkout). Orchestrated by pure Qadav [tools/qadav_boot.ydv](../tools/qadav_boot.ydv) via `cmd.exe`.
4. **CI Dependencies:** [.github/workflows/ci.yml](../.github/workflows/ci.yml) (`actions/checkout@v4`, `shell: cmd`, `qyn_stage0_seed.exe`, `qadav_boot.ydv`, `qadav_ci_runner.ydv`). Zero `pwsh`/PowerShell.
5. **Developer Tooling Dependencies:** Pure Qadav (`tools/qyn_cli.ydv`, `qadav_lsp.ydv`, `qadav_dbg.ydv`, `qpk_cli.ydv`).
6. **Installer Dependencies:** [install_qadav.bat](../install_qadav.bat) (pure `cmd` batch + `qadav_boot.exe` + 4 `.ydv` tools).
7. **Documentation-Only / Historical References:** `benchmarks/PHASE11_SPEED_BENCHMARKS.md`, `playground/app.js`, `projects/industrial_diagnostics_agent/README.md`, `projects/industrial_diagnostics_agent/.vscode/tasks.json`, `selfhost/README.md`, `docs/MILESTONE_ARCHIVE.md` contain historical prose/comments mentioning `clang` or deleted `.ps1` scripts; none are invoked by build/CI/runtime.
8. **Test-Only Dependencies:** Pure Qadav ([tests/qadav_native_suite.ydv](../tests/qadav_native_suite.ydv), [tests/qadav_ci_runner.ydv](../tests/qadav_ci_runner.ydv)).
