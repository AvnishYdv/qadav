# M94 Dependency Ledger

## 1. Core Compiler, Runtime, Linker & Stdlib (Zero External Core Dependencies)
- `bin/qyn_native.exe` (`530,944 B`, `SHA256=2AE5E735EBC5D424B8B8BC7020B71EDD760EA94401519451F3CA70722589F7EC`): Self-hosted pure-`.ydv` native Windows x86-64 PE32+ compiler.
- `compiler/qyn_native.ydv`, `compiler/qyn_ir.ydv`, `compiler/qyn_regalloc.ydv`, `compiler/qyn_incremental.ydv`, `compiler/qyn_linker.ydv`: Pure Qadav (`.ydv`) source only.
- **OS APIs Used at Runtime:** Windows `kernel32.dll` (`VirtualAlloc`, `CreateFileA`, `WriteFile`, `ReadFile`, `GetFileSize`, `CloseHandle`, `ExitProcess`, `GetStdHandle`, `GetCommandLineA`) and `secur32.dll`/`ws2_32.dll` where applicable for TLS/network stdlib.

## 2. Build & CI Status (Mission E)
- `Makefile`: Default `all`, `build`, `bootstrap`, `test`, `test-m94`, `test-m92`, `test-qnmf`, `ci` use ONLY `bin/qyn_native.exe` + PowerShell test runners. Legacy Go targets are isolated under `legacy-go-*` and are never invoked by default.
- `.github/workflows/ci.yml`: Primary `native-bootstrap-and-test` job runs on `windows-latest` with zero Go and zero LLVM/Clang installation. Legacy `legacy-go-compat` runs only on manual `workflow_dispatch`.

## 3. External Toolchains on Host
- `clang`, `dotnet`, `javac`: Externally `BLOCKED` on host (not required by Qadav native compiler/linker/runtime).
- `python`: Used only as an independent binary/PE32+ header verifier in test scripts, never in the Qadav compiler or runtime path.
