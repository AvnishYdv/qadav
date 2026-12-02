# M96 Dependency Independence Audit

**Milestone:** M96  

## 1. Core Compiler & Runtime Dependencies
- **Zero C / C++ / Go / Rust / Python / LLVM in the native compiler:** `bin/qyn_native.exe` is compiled from pure `.ydv` (`compiler/qyn_native.ydv`, `qyn_ir.ydv`, `qyn_regalloc.ydv`, `qyn_linker.ydv`, `qyn_incremental.ydv`) using only Win32 `kernel32.dll` (`VirtualAlloc`, `CreateFileA`, `WriteFile`, `ReadFile`, `CloseHandle`, `ExitProcess`, `GetStdHandle`).
- **Build & CI (`Makefile`, `.github/workflows/ci.yml`):** Native-first `bootstrap`, `test-m96`, `test-m95`, `test-m94`, `test-m92`. Legacy Go targets remain isolated under `legacy-go-*`.
- **Host SDK Status (Re-verified in M96 baseline audit):** `clang`, `dotnet`, `javac` remain externally `BLOCKED` on host and are not required for any native Qadav build or test.
