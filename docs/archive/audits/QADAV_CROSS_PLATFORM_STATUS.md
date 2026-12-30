# Qadav Cross-Platform Status

## Target Matrix & Verification Scope

| Platform Target | Binary Format / Emitter | Status on Current Windows x64 Host | Native Execution Coverage |
|---|---|---|---|
| **Windows x64** (Primary Native Target) | PE32+ (`0x8160` HIGH_ENTROPY_VA + DYNAMIC_BASE + NX_COMPAT), COFF multi-object linking, `--dll` `.edata` | Built & executed natively (`bin/qyn_native.exe`, 7 tools, 13/13 real apps, 48/48 stdlib `--check`, `CI-01..11`, bootstrap `--self-host` & `--from-seed`) | Directly verified locally in Stage 6 gate (`EXIT=0`) |
| **Linux x86_64** | Standalone ELF64 (`internal/qadav_native/elf_emitter.ydv`) | Cross-binary emitted locally on Windows via `tests/emit_cross_bins.ydv` -> `bin/qadav_linux_hello` (`GATE_XBIN: CMP=0 RUN=0`) | Scheduled & executed on `ubuntu-latest` in `.github/workflows/ci.yml` (cannot execute ELF64 directly on Windows host without WSL/Linux runner) |
| **macOS x86_64** | Standalone Mach-O 64 (`internal/qadav_native/macho_emitter.ydv`: `__LINKEDIT`, `LC_LOAD_DYLINKER`, `LC_LOAD_DYLIB`, `LC_SYMTAB`, `LC_DYSYMTAB`, `LC_BUILD_VERSION`, ad-hoc `LC_CODE_SIGNATURE` with FIPS 180-4 SHA-256 page hashes, W^X `maxprot=5`) | Cross-binary emitted & audited locally on Windows via `tests/emit_cross_bins.ydv` -> `bin/qadav_macos_hello` and `tests/test_area_a_compiler_hardening.ydv` (`GATE_XBIN: CMP=0 RUN=0`, `GATE_A_RUN=0`) | Scheduled & executed on `macos-15-intel` in `.github/workflows/ci.yml` (cannot execute Mach-O 64 directly on Windows host) |
| **Optional GPU Compute** | SPIR-V 1.5 (`internal/qadav_native/spirv_emitter.ydv` + `vulkan-1.dll`) | Locally verified `SPIRV_1_5_EMIT_OK words=42 bytes=168`, `VULKAN_ICD=PRESENT` (`Intel(R) HD Graphics 520`, `1.3.215`), `AVX2_VECTOR_CHECKSUM=1476370432` in `CI-11` | Verified locally on Windows host (`CI-11`) |

## Honest Scope Statement
On this Windows x64 workspace, native runtime execution is locally verified for Windows x64 PE32+ binaries and Windows GPU/AVX2 compute. Linux ELF64 and macOS Mach-O 64 verification in this local run covers emitter structural correctness (`emit_cross_bins.ydv` and `test_area_a_compiler_hardening.ydv`); OS kernel loader execution on Linux/macOS takes place only on GitHub Actions runners configured in `.github/workflows/ci.yml` and was not re-triggered from this unpushed local branch.
