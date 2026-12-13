# Qadav Toolchain Setup Guide

**Qadav (`.ydv`)** is a self-hosted, zero-external-dependency native programming language. Core builds on Windows x64 require **no C compiler, no Go, no Python, no Rust, no PowerShell, and no LLVM/Clang**.

---

## 1. Prerequisites (Windows x64 Native Host)

- **Operating System:** Windows 10 or Windows 11 (x64)
- **RAM:** 8 GB or greater (CPU-first; optional Vulkan 1.3 GPU ICD if present)
- **Tools Required:** Standard Windows `cmd.exe` (Git optional for source checkout)

Verify the bundled toolchain immediately with `cmd.exe`:

```cmd
bin\qyn_cli.exe doctor
```

---

## 2. Clean Bootstrap & Rebuild from Scratch

### A. Stage0 Cold Seed Rebuild (Recoverable Bootstrap Chain)
The repository includes the frozen, SHA-256-verified Stage0 seed compiler at `bootstrap\stage0\qyn_stage0_seed.exe` (hash recorded in `bootstrap\stage0\SEED_SHA256.txt`).

```cmd
:: Verifies Stage0 SHA-256 via Windows BCrypt before executing 3-stage bootstrap
bin\qadav_boot.exe --from-seed
```

### B. Stage0-Independent 3-Stage Fixed-Point Bootstrap
```cmd
:: Rebuilds Stage1 -> Stage2 -> Stage3 purely from compiler\qyn_native.ydv
bin\qadav_boot.exe --self-host
```

Both modes prove `Stage1 == Stage2 == Stage3` (`1,183,232 B`) with NIST FIPS-202 SHA3-256 verification.

---

## 3. Daily Developer Workflow

```cmd
:: Compile any program with Unified IR + AVX2/FMA
bin\qyn_native.exe examples\real_apps\app01_cli_calc.ydv -I stdlib --ir-backend -o bin\app01.exe
bin\app01.exe

:: Run unified developer CLI (check / build / run / test / bench / clean)
bin\qyn_cli.exe run examples\real_apps\app01_cli_calc.ydv

:: Rebuild developer tools from .ydv source
bin\qyn_native.exe tools\qadav_build.ydv -I stdlib --ir-backend -o bin\qadav_build.exe
bin\qyn_native.exe tools\qadav_lsp.ydv -I stdlib --ir-backend -o bin\qadav_lsp.exe
bin\qyn_native.exe tools\qadav_dbg.ydv -I stdlib --ir-backend -o bin\qadav_dbg.exe
bin\qyn_native.exe tools\qpk_cli.ydv -I stdlib -I tools --ir-backend -o bin\qpk.exe
```

---

## 4. Cross-Platform Binary Emission & CI Verification (Linux ELF64 / macOS Mach-O 64)

On Windows x64, `internal\qadav_native\elf_emitter.ydv` and `internal\qadav_native\macho_emitter.ydv` (Mach-O single-page payload capped at `<= 3,456 B`) emit minimal freestanding Linux x64 ELF64 and macOS x64 Mach-O 64 binary containers verified structurally on Windows (`tests\emit_cross_bins.ydv`); they are not full `--target` `.ydv` compiler backends, and Windows x64 PE32+ is the locally verified compiler target:

```cmd
bin\qyn_native.exe tests\emit_cross_bins.ydv -I stdlib -I internal\qadav_native --ir-backend -o bin\emit_cross.exe
bin\emit_cross.exe
```

Native OS execution of the emitted ELF64 and Mach-O 64 binaries is verified on `ubuntu-latest` and `macos-15-intel` runners in `.github/workflows/ci.yml`.
