# Qadav Defect Remediation Report

All remediations were executed cleanly on branch `ecosystem-hardening` from `e26a454` in staged, regression-tested commits while keeping `main` and protected tags untouched and maintaining `EXT_CORE_FILES=0`.

## Commit & Stage Timeline

| Stage | Commit SHA | Modules Hardened | Verification Gate Passed |
|---|---|---|---|
| **Stage 1** | `b068f95` | `compiler/qyn_ir.ydv`, `compiler/qyn_regalloc.ydv`, `compiler/qyn_linker.ydv`, `compiler/qyn_native.ydv`, `internal/qadav_native/macho_emitter.ydv`, `stdlib/*`, `tests/test_area_a_compiler_hardening.ydv` | `--self-host` (`Stage1==Stage2==Stage3`), `--stdin`, `qadav_ci_runner`, `test_area_a_compiler_hardening` |
| **Stage 2** | `c9f4e4d` | `compiler/qyn_native.ydv` (`to_i64` IR typing), 20 `stdlib/*.ydv` modules, 6 `internal/qadav_native/*.ydv` modules, `tests/test_area_c_stdlib_hardening.ydv` | `--self-host` (`1183232 B`), `48/48` stdlib `--check`, `qadav_stdlib_verify`, `test_stdlib_audit_mission3`, `test_area_c_stdlib_hardening` |
| **Stage 3** | `198a603` | `tools/qadav_boot.ydv`, `tools/qadav_build.ydv`, `tools/qyn_cli.ydv`, `tests/test_area_bg_build_cli.ydv` | `--from-seed` (`BOOTSTRAP_SEED_SHA256_VERIFIED:1`), `--self-host`, `qyn_cli doctor`, `test_area_bg_build_cli` (`AREA_BG_BUILD_CLI_PASS`) |
| **Stage 4** | `51520a4` | `tools/qadav_lsp.ydv`, `tools/qadav_dbg.ydv`, `tests/test_area_de_lsp_dbg.ydv` | `test_ecosystem_closure_mission6` (`E2E_04`, `E2E_05`), `test_area_de_lsp_dbg` (`AREA_DE_LSP_DBG_PASS`) |
| **Stage 5** | `0854e5c` | `tools/qpk_trust.ydv`, `tools/qpk_remote.ydv`, `tools/qpk_cli.ydv`, `tests/test_area_f_qpk_security.ydv` | `test_qpk_security_mission5` (`M5_RUN=0`), `test_ecosystem_closure_mission6` (`M6_RUN=0`), `test_area_f_qpk_security` (`AREA_F_QPK_SECURITY_PASS`) |
| **Stage 6** | `7f97d0d` | `stdlib/qnmf_agent.ydv` & `tests/qadav_zero_loophole_audit.ydv` (`call_ptr` 9-arg unification + `FreeLibrary`), `README.md`, `docs/{SETUP,TOOLS_SPEC,QUICKSTART_FOR_DEVS,STDLIB,GUIDE}.md`, 9 audit reports | Full Regression Gate (`57/57 + 20/20` ZLA, `test_qnmf_agent_e2e`, `100/100`, `CI-01..11`, `13/13` real apps, `25/25` patents, `48/48` stdlib `--check`, ASLR `0x8160`) |
| **Stage 7** | *(post-review closure)* | `compiler/qyn_native.ydv` (`qyn_parse_float_bits` overflow/hang fix `F-01`), `tools/qpk_cli.ydv` (`qpk init` non-clobber), `tools/qyn_cli.ydv` (SDK path discovery & hint formatting `F-02`/`F-11`), `tools/qadav_release.ydv` (`dist/qadav-windows-x64/`), `.github/workflows/ci.yml` (`ecosystem-hardening` + full Area/Baseline/ZLA CI coverage), `tests/test_area_{a,bg,c,f}*.ydv` (float hang, `--dll` export, subdir `qyn_cli`+`qpk init`, `qnmf_cognition`, live Schannel untrusted/wrong-CN TLS reject), synced docs (`QADAV_LANGUAGE_SPEC.md`, `GUIDE.md`, `PATENT_IMPLEMENTATION_MATRIX.md`, `TEST_AND_VERIFICATION_REPORT.md`, `TOOLS_SPEC.md`, `SETUP.md`, `QUICKSTART_FOR_DEVS.md` BOM) | Re-bootstrapped `--from-seed` + `--self-host` (`Stage1==Stage2==Stage3`), all 9 tools rebuilt, full 24+ suite matrix & fresh-clone audit (`FAIL=0`) |

## Notable Defect Patterns Resolved
1. **Ununified FFI Arity Across Merged Imports:** `stdlib/qnmf_agent.ydv` and `tests/qadav_zero_loophole_audit.ydv` declared 7-arg `@call_ptr` while `filesystem.ydv` and `ed25519.ydv` declared 9-arg `@call_ptr`, causing `code=5` when imported together. All stdlib/test call sites now use the standard 9-arg `@call_ptr` declaration.
2. **Win32 Handle & Memory Lifecycle Leaks:** Paired `LoadLibraryA` with `GetProcAddress("FreeLibrary")` + `call_ptr` and `VirtualAlloc` with `VirtualFree` across `qadav_boot`, `qadav_build`, `qyn_cli`, `qadav_lsp`, `qadav_dbg`, `qpk_cli`, `qpk_remote`, `qpk_trust`, and `qnmf_agent`.
3. **Silent Truncation & Fail-Open Defaults Removed:** Hardened keyring size limits, JSON response appends, Schannel renegotiation/cleanup, debugger `[RSP]`/`[RBP+64]` code-bound validation, and missing-index QPK lockfile verification to fail closed.
