# M93 Native Self-Host Parity Report

- **Production Native Compiler (`bin/qyn_native.exe`):** `BIN == S1 == S2 == S3 == S4` (`E03EE1A4A606FF7AA8C7115F9F5FC5FDE95B3388F91D0088C07AA0F526703C3D`).
- **Pure-`.ydv` Backend Modules:** `compiler/qyn_ir.ydv`, `compiler/qyn_regalloc.ydv`, `compiler/qyn_incremental.ydv` all compile natively with `bin/qyn_native.exe`.
- **Self-Host Frontend (`selfhost/ast_nodes.ydv`, `selfhost/checker.ydv`):** Both pass `bin/qyn_native.exe --check` (`ast=0, chk=0`).
