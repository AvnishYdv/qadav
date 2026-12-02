# M95 Dependency Independence Audit

| Category | Required Dependencies | Absent / Optional |
|---|---|---|
| **1. Bootstrap Qadav (`Stage0 -> Stage1 -> Stage2 -> Stage3`)** | `bin/qyn_native.exe` + `.ydv` sources + Windows `kernel32.dll` | **Zero** Go, LLVM, Clang, LLD, C/C++, C#, Python, Rust |
| **2. Compile & Link Ordinary `.ydv` / `.obj` Programs** | `bin/qyn_native.exe` (`--ir-backend`, `--link`, `--incremental`) | **Zero** external compilers or linkers |
| **3. CI / Build (`Makefile`, `.github/workflows/ci.yml`)** | `bin/qyn_native.exe` + PowerShell test runners (`test-m95`, `test-m94`, `test-m92`) | Go/LLVM removed from default `make` and push/PR CI (`legacy-go-*` / `workflow_dispatch` only) |
| **4. Optional External Validation** | `python` (PE32+ header & binary verification in test scripts) | `clang`, `dotnet`, `javac` are externally `BLOCKED` on host (not needed by Qadav) |
