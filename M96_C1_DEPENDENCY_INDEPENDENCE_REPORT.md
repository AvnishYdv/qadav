# M96-C1 Dependency Independence Report

**Tested Commit:** `def6805bea9b004396a077713fc5affe62d1dbcd`  
**Date & Environment:** 2026-12-02, Windows 10/11 x64  

## 1. Build-Time vs Runtime Dependency Audit

| Dependency | Runtime (`.exe` produced by `qyn_native.exe`) | Build-Time (`scripts/bootstrap.ps1`, CI, Tests) | Notes |
|---|---|---|---|
| **C / C++ source or binaries** | **No** | **No** | Zero `.c`/`.cpp` files or MSVC/GCC |
| **LLVM / Clang / LLD** | **No** | **No** | Pure Qadav IR -> x86-64 -> COFF -> PE32+ |
| **Go (`cmd/qyn`)** | **No** | **No** | `cmd/qyn` retired; `legacy-go-*` targets unused |
| **Rust** | **No** | **No** | Not used |
| **Python** | **No** | **Optional (Test Inspection Only)** | Used in `test_m94`/`test_m95` to inspect PE32+ headers (`struct`); not used by `bootstrap.ps1` or `qyn_native.exe` |
| **PowerShell (`pwsh`)** | **No** | **Yes (Orchestration & Test Runner)** | `scripts/bootstrap.ps1`, `Makefile`, and `.ps1` test suites use PowerShell |
| **Prebuilt Stage 0 Seed** | **No** | **Yes (`bootstrap/stage0/qyn_stage0_seed.exe`)** | Tracked in Git with SHA-256 manifest; required to break self-hosting circularity |
| **External Network Downloads** | **No** | **No** | Zero downloads during bootstrap, compilation, or tests |
| **OS Runtime (`kernel32.dll`)** | **Yes** | **Yes** | Standard Windows x64 Win32 API (`VirtualAlloc`, `CreateFileA`, `WriteFile`, `ReadFile`, `CloseHandle`, `GetCommandLineA`, `GetStdHandle`, `ExitProcess`) |

## 2. Honest Assessment
Qadav's compiled executables and native compiler core (`compiler/qyn_native.ydv` + `qyn_ir.ydv` + `qyn_regalloc.ydv` + `qyn_linker.ydv` + `qyn_incremental.ydv`) have zero C/Go/Rust/Python/LLVM dependencies, but **clean-clone bootstrapping currently relies on a tracked Stage 0 PE32+ seed (`qyn_stage0_seed.exe`) and PowerShell orchestration**.

**Status:** **PASS**
