# Learn Qadav (1/3): Getting Started

Qadav (`.ydv`) is a self-hosted, compiled systems and AI programming language with zero external runtime dependencies (`EXT_CORE_FILES=0`).

## Quick Start (Windows)
```powershell
# Verify installed toolchain
qyn_cli doctor

# Create a hello program
@'
process main() -> int64 {
    emit "Hello from Qadav!\n";
    yield 0;
}
'@ | Set-Content hello.ydv

# Build and run a native Win64 executable
qyn_cli build hello.ydv -o hello.exe
.\hello.exe
```

## Multi-File Projects
Place modules inside `src/` alongside `qadav.pkg`. Running `qyn_cli build src\main.ydv -o app.exe` automatically discovers sibling modules in `src\` and `.qpk\deps\`.

## Core Tools
- `qyn_cli` — project CLI (`new/init/build/run/test/bench/check/clean/version/doctor`)
- `qyn_native` — self-hosted Unified IR + AVX2/FMA native compiler
- `qpk` — package manager (SemVer, SHA3-256 lockfiles, Ed25519 signatures)
- `qadav_build` — incremental build tool
- `qadav_dbg` — native debugger (Win64 `.qdbg v2`, Linux `ptrace`)
- `qadav_lsp` — JSON-RPC 2.0 language server
