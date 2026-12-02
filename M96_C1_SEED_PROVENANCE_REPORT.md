# M96-C1 Seed Provenance Report

**Tested Commit:** `def6805bea9b004396a077713fc5affe62d1dbcd`  
**Date & Environment:** 2026-12-02, Windows x64  

## 1. Stage 0 Seed Identification & Provenance
- **Tracked Artifact:** `bootstrap/stage0/qyn_stage0_seed.exe`
- **Manifest:** `bootstrap/stage0/SEED_SHA256.txt`
- **SHA-256:** `3E66AB39C91A89941216BD5D310C0728246E36530780D1F4ACCFAFB87D5EB515`
- **Size:** `530,944` bytes
- **Origin:** 3-stage self-hosted fixed-point output from M96 commit `bc7d8b621cf11bd6f01d26cf3a8d1dd0a5866564` (`compiler/qyn_native.ydv`).

## 2. Why Stage 0 Is Technically Necessary
- Legacy Go `cmd/qyn` is no longer present in the repository.
- Legacy PowerShell `compiler/qyn_native.ps1` cannot parse `compiler/qyn_stage1_boot.ydv` or `compiler/qyn_native.ydv` (`rc=2`).
- Therefore, bootstrapping `compiler/qyn_native.ydv` from a fresh Git clone without external compilers requires a verified Stage 0 binary seed (analogous to Rust `stage0` / OCaml `boot/ocamlc`).

## 3. Verification & Limitations
- **Command:** `powershell -ExecutionPolicy Bypass -File scripts/bootstrap.ps1`
- **Integrity Check:** `scripts/bootstrap.ps1` validates MZ/PE magic (`0x4D 0x5A`), exact byte size (`530,944`), and SHA-256 (`3E66AB39...`) before executing Stage 0.
- **Limitation:** Stage 0 is a prebuilt x86-64 Windows PE32+ binary; independent trust without trusting Stage 0 requires a Diverse Double-Compiling (DDC) build from an independent compiler.

**Status:** **PASS**
