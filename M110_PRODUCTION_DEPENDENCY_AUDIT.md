# M110 Production Dependency Audit

| Category | Dependency | When Used | Mandatory? | Notes |
|---|---|---|---|---|
| Compiler / Linker | None (Pure `.ydv` `bin/qyn_native.exe`) | Build & Self-host | Yes (Self-hosted) | Zero Clang, Zero LLVM, Zero LLD, Zero Go, Zero Rust, Zero C/C++ runtime |
| OS APIs | `KERNEL32.dll` (13 imports: `ExitProcess`, `GetStdHandle`, `WriteFile`, `VirtualAlloc`, `CreateFileA`, `ReadFile`, `CloseHandle`, `GetFileSize`, `DeleteFileA`, `GetTickCount64`, `Sleep`, `GetCommandLineA`, `VirtualFree`) | Runtime | Yes (Windows OS ABI) | OS syscall layer, not a programming-language dependency |
| Optional Networking / TLS | `WS2_32.dll`, `Schannel` | `stdlib/http.ydv` / distributed TCP | Optional | Loaded only by networking/TLS programs |
| Build / Test Runner | PowerShell (`scripts/*.ps1`), Python (`ctypes` DLL test) | Test / CI only | No (for compiled binaries) | Compiled `.exe`/`.dll` binaries have zero PowerShell/Python dependency |
