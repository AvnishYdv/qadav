# Qadav — Cross-Platform & CI Verification Report

**Host Architecture Audited:** Windows x64 (`c:\Users\avnis\Downloads\Qadav`)  
**Non-Windows Targets Audited:** Linux x86-64 (`ELF64`), macOS x86-64 (`Mach-O 64`)

---

## 1. Status Overview

| Target / Artifact | Compilation / Emission | Native Execution | Verdict |
|---|---|---|---|
| **Windows x64 PE32+ (`.exe`, `--dll`)** | **Verified (`RC=0`)** across fresh-clone bootstrap, tools, stdlib, 13 real apps, `0x8160` ASLR/DEP | **Verified (`RC=0`)** locally across 23 test suites | **VERIFIED** |
| **Linux x86-64 (`elf_emitter.ydv`)** | Emits `8,192 B` `ET_EXEC` (`EM_X86_64=62`, `PT_LOAD` RX/R) for minimal `sys_exit(42)` stub | **NOT VERIFIED locally** (Windows host; `.github/workflows/ci.yml` `ubuntu-latest` job not run on `ecosystem-hardening`) | **STRUCTURAL ONLY / EXEC NOT VERIFIED (`F-03`)** |
| **macOS x86-64 (`macho_emitter.ydv`)** | Emits `4,224 B` `MH_MAGIC_64` (`0xFEEDFACF`), `10` load cmds, `W^X` `maxprot=5`, `LC_BUILD_VERSION`, `SHA-256` `CS_CodeDirectory` | **NOT VERIFIED locally** (Windows host; `.github/workflows/ci.yml` `macos-15-intel` job not run on `ecosystem-hardening`) | **STRUCTURAL ONLY / EXEC NOT VERIFIED (`F-03`)** |

---

## 2. Structural Capabilities vs Limitations of Cross Emitters

1. **Not Wired Into Main Compiler (`compiler/qyn_native.ydv`):**
   - Inspection of `compiler/qyn_native.ydv` confirms there is **no `--target linux` or `--target macos` pipeline**. User `.ydv` programs cannot be compiled to Linux ELF64 or macOS Mach-O 64 executables.
   - `tests/emit_cross_bins.ydv` manually fills raw x86-64 syscall machine-code buffers (`12 B` for Linux `sys_exit(42)`, `12 B` for macOS `0x02000001` `exit(42)`) and calls `elf_write_exe` / `macho_write_exe`.
2. **Hard Size Ceiling in `internal/qadav_native/macho_emitter.ydv`:**
   - Line 275 & 292: `__TEXT` is fixed to one 4096-byte page (`code_off = 640`), capping payload at `code_len <= 3456` bytes.
   - The Stage 1 fix in `macho_emitter.ydv:292-295` now returns `-4` cleanly instead of silently truncating code past `3456` bytes (`AREA_A_COMPILER_HARDENING_PASS` verified `mo_rc == -4`).
3. **Byte-Level Header Verification Executed:**
   - `bin\qadav_linux_hello`: `len=8192`, magic `7F 45 4C 46`, `e_type=2` (`ET_EXEC`), `e_machine=62` (`EM_X86_64`).
   - `bin\qadav_macos_hello`: `len=4224`, magic `0xFEEDFACF` (`MH_MAGIC_64`), `cputype=0x1000007` (`CPU_TYPE_X86_64`), `ncmds=10`.

---

## 3. GitHub Actions CI Gap Analysis (`.github/workflows/ci.yml`)

1. **Branch Trigger Gap:** `.github/workflows/ci.yml:3-10` triggers on pushes/PRs to `main` and `develop` (plus `workflow_dispatch`). Pushing/creating `ecosystem-hardening` does not automatically run Linux/macOS CI checks before merging unless triggered via PR or manual `workflow_dispatch`.
2. **Suite Coverage Gap (`F-08`):** Even when `.github/workflows/ci.yml` executes on `windows-latest`, it runs only 4 steps (`qadav_boot`, `qadav_ci_runner`, `qadav_stdlib_verify`, `emit_cross_bins`), skipping:
   - `tests/qadav_100_tests.ydv`
   - `tests/qadav_zero_loophole_audit.ydv`
   - `tests/test_area_{a,bg,c,de,f}*.ydv`
   - `tests/test_qpk_security_mission5.ydv` & `tests/test_ecosystem_closure_mission6.ydv`
   - `tests/qnmf_v8_eval.ydv`, `tests/test_qnmf_agent_e2e.ydv`, `tests/test_25_patents_full.ydv`
   - `examples/real_apps/app01..13`
