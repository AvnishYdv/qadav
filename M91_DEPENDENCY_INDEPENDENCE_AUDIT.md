# QADAV (.ydv) — DEPENDENCY & INDEPENDENCE AUDIT (M91)

| Dependency | Currently Required | Purpose | Replacement | Independence Status |
|---|---|---|---|---|
| **Windows OS (`Kernel32`, `WS2_32`, `Secur32`)** | Yes (Runtime) | VirtualAlloc, File I/O, Winsock2, Schannel TLS | Native OS ABI | **OS-NATIVE** |
| **Qadav Self-Hosted Compiler (`bin/qyn_native.exe`)** | Yes (Build) | Compiles `.ydv` -> PE32+ `.exe`/`.dll` directly | Self-hosted (`S2==S3==S4`) | **INDEPENDENT** |
| **PowerShell** | Test harness only | Runs `scripts/test_*.ps1` | Optional (can be replaced by `.ydv` test runner) | **TEST-ONLY** |
| **Python / Rust / Go** | Interop tests only | QIC v1.0 DLL interop verification | Not needed for core Qadav | **INTEROP-ONLY** |
| **LLVM / Clang / LLD** | No (Core); Legacy C/LLVM tests | Legacy `verify_full_ecosystem` SHA3 test | Pure-`.ydv` `qyn_native.exe` | **BLOCKED (missing `libcmt.lib`)** |
| **.NET SDK / JDK** | No | Optional C#/Java interop | Not installed | **BLOCKED (missing SDK)** |
