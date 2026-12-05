# Native Independence Closure — Phase 1 Complete Dependency Matrix

**Date:** 2026-12-05  
**Scope:** All tracked files in `AvnishYdv/qadav` (`7a29a1c`).

| Artifact / Dependency | Location | Purpose | When Needed | Classification | Action |
|---|---|---|---|---|---|
| Self-hosted compiler (`qyn_native.ydv`, `qyn_ir.ydv`, `qyn_regalloc.ydv`, `qyn_linker.ydv`, `qyn_incremental.ydv`) | `compiler/` | Lexer, parser, type/borrow checker, Unified IR, x64 regalloc, PE32+/COFF linker | Build time | **PERMANENT (QADAV NATIVE)** | Preserve |
| Pure Qadav Stdlib (`.ydv`) | `stdlib/` | Memory (`MemTracker`, `ProvPtr`, `SafeBuffer`, `QRegion`), `AutoHeap` GC, concurrency, JSON/CSV, QNMF, patents | Build & Runtime | **PERMANENT (QADAV NATIVE)** | Preserve |
| Windows x64 OS APIs (`KERNEL32.dll`, `WS2_32.dll`, `SECUR32.dll`, `CRYPT32.dll`) | Win32 IAT in PE32+ | `VirtualAlloc`, `VirtualFree`, `CreateFileA`, `ReadFile`, `WriteFile`, `CreateThread`, `ExitProcess`, sockets, TLS | Runtime | **OPERATING SYSTEM INTERFACE** | Preserve (OS interface, not language dep) |
| Stage 0 Seed Binary (`qyn_stage0_seed.exe`) | `bootstrap/stage0/` | Precompiled Win64 PE32+ seed to break chicken-and-egg bootstrap | Clean bootstrap | **TEMPORARY / SEED BINARY** | Disclose honestly; use pure Qadav `tools/qadav_boot.ydv` (no PowerShell!) |
| PowerShell Bootstrap (`scripts/bootstrap.ps1`) | `scripts/` | Runs 3-stage bootstrap & SHA-256 comparison via PowerShell | Build/Bootstrap | **REMOVAL REQUIRED** | Replace with pure Qadav `tools/qadav_boot.ydv` + native cmd/exe |
| CI Workflow (`.github/workflows/ci.yml`) | `.github/workflows/` | GitHub Actions CI referencing `pwsh` and 25+ deleted `.ps1` scripts | CI time | **REMOVAL / REPLACEMENT REQUIRED** | Rewrite to use `cmd` + `bootstrap/stage0/qyn_stage0_seed.exe` + pure Qadav `qadav_boot.exe` & `qadav_test_suite.exe` |
| Legacy `Makefile` & `install_qadav.bat` & `.golangci.yml` | Root | References `powershell.exe`, `bin/qyn.exe`, deleted `.ps1` scripts, Go linter | Unused/Broken | **REMOVAL REQUIRED** | Clean / replace `install_qadav.bat` with pure native batch/CLI or remove stale refs |
| Legacy PS1 Compiler (`compiler/*.ps1`, `compiler/*.psm1`) | `compiler/` | Obsolete PowerShell prototype compiler | Unused | **LEGACY UNUSED CODE** | Remove |
| `scripts/install-llvm.sh` & `scripts/bootstrap.sh` | `scripts/` | External LLVM setup / legacy shell script | Unused | **LEGACY UNUSED CODE** | Remove |
| `internal/runtime/*.h` (45 files) | `internal/runtime/` | Obsolete C runtime headers not used by `.ydv` compiler | Unused | **LEGACY UNUSED CODE** | Remove |
| `tmp_m105..m108_tests/*.obj` (17 files) | `tmp_m10*_tests/` | Leftover test `.obj` artifacts | Unused | **REMOVAL REQUIRED** | Remove |
| `projects/industrial_diagnostics_agent/**/*.ps1` (2 files) | `projects/` | PowerShell telemetry/verify helpers | Test-only legacy | **REMOVAL REQUIRED** | Remove or replace with `.ydv` |
