# Qadav Final Regression Evidence (`ecosystem-hardening`)

All results below were executed directly against the final post-edit workspace on branch `ecosystem-hardening` (base `e26a454`, commits `b068f95`..`7f97d0d` + Stage 7 pre-merge closure) using pure Qadav native binaries.

## Mandatory Release & Hardening Gate Results

| # | Command / Suite | Exit Code(s) | Exact Observed Evidence |
|---:|---|---|---|
| 1 | `.\bin\qadav_boot.exe --self-host` | `0` | `BOOTSTRAP_MODE:STAGE0_INDEPENDENT`, `BOOTSTRAP_STAGE1_EQ_STAGE2_EQ_STAGE3_BYTES:1183744`, `SHA3_W0:-5217718009571908040` |
| 2 | `.\bin\qadav_boot.exe --from-seed` | `0` | `BOOTSTRAP_SEED_SHA256_VERIFIED:1`, `BOOTSTRAP_STAGE2_EQ_STAGE3_BYTES:1183744`, same SHA3-256 fixed point |
| 3 | `.\bin\qadav_ci_runner.exe` | `0` | `CI-01..CI-11` ALL PASS (`BENCH_INT50M_MS:63`, `QADAV_MED_INT50M_US:56627`, `QADAV_MED_ARRSUM_US:995`, `SCHANNEL_TLS_LOOPBACK_ROUNDTRIP=OK`, `VULKAN_API_VER=1.3.215`, `AVX2_VECTOR_CHECKSUM=1476370432`) |
| 4 | `.\bin\qadav_stdlib_verify.exe` | `0` | `[PASS] ALL 12 STDLIB MODULES VERIFIED NATIVELY` |
| 5 | `stdlib/*.ydv --check` (`48` files) | `0` | `STDLIB_CHK_TOTAL=48 FAIL=0` |
| 6 | `tests\test_stdlib_audit_mission3.ydv` | `CMP=0 RUN=0` | `STDLIB_MISSION3_AUDIT_PASS=ALL_SECTIONS` |
| 7 | `tests\qadav_100_tests.ydv` | `CMP=0 RUN=0` | `BASELINE_100_TESTS_SCORE=100/100` |
| 8 | `tests\qadav_zero_loophole_audit.ydv` | `CMP=0 RUN=0` | `AUDIT_EDGE_PASSED:22`, `AUDIT_NEG_COMPILE_PASSED:18`, `AUDIT_TRAPS_PASSED:18`, `STRESS_20X_CODE10_PASS:20`, `AUDIT_PHASE8_10K_LEAK_AND_TAMPER:PASS` (`57/57 + 20/20`) |
| 9 | `tests\test_div_pow2.ydv` | `CMP=0 RUN=0` | Exact pow2 signed division & `INT64_MIN` checks pass |
| 10 | `tests\test_qv6_fd.ydv` | `CMP=0 RUN=0` | `[PASS] ALL 15 QNMF-V6 PARAMETER GROUPS VERIFIED < 0.00000001 FINITE DIFFERENCE` |
| 11 | `tests\qnmf_v8_eval.ydv` | `CMP=0 RUN=0` | `QV8_FD_15x2_OK=30/30`, `QV8_AXIS5_3HOP_REV_SEEDS=5`, `QV8_CONTINUAL_RETENTION=5`, `QV8_LM_5SEED_WINS_VS_TF=5`, `QV8_SURGICAL_UNLEARN=PASS`, `QNMF_V8_ALL_GATES=PASS` |
| 12 | `tests\test_qnmf_agent_e2e.ydv` | `CMP=0 RUN=0` | `QAG_MULTIHOP_REV=4/4`, `QAG_ECRA_OOD_ABSTAIN=4/4`, `0xDEADBEEF` traps OK, `QAG_E2E_ALL_GATES=PASS TOTAL_US=25972` |
| 13 | `tests\test_25_patents_full.ydv` | `CMP=0 RUN=0` | `PATENTS_25_FULL_PASS=25/25` |
| 14 | `tests\test_p9_breakthrough.ydv` | `CMP=0 RUN=0` | `SGR_SM_D32_5SEEDS: RET_A=95% RET_B=95% ACQ_C=95%`, `AMDER_5SEEDS: EASY_ACC=20/20 OOD_UNCERTAIN=5/5` |
| 15 | `tests\test_qpk_security_mission5.ydv` | `CMP=0 RUN=0` | `QPK_MISSION5_ALL_11_SECURITY_TESTS_PASS` |
| 16 | `tests\test_ecosystem_closure_mission6.ydv` | `CMP=0 RUN=0` | `MISSION6_ECOSYSTEM_CLOSURE_ALL_PASS` (`E2E_01..05`, `ADV_01..11`) |
| 17 | `tests\test_area_a_compiler_hardening.ydv` | `CMP=0 RUN=0` | `AREA_A_COMPILER_HARDENING_PASS` |
| 18 | `tests\test_area_bg_build_cli.ydv` | `CMP=0 RUN=0` | `AREA_BG_BUILD_CLI_PASS` |
| 19 | `tests\test_area_c_stdlib_hardening.ydv` | `CMP=0 RUN=0` | `AREA_C_STDLIB_HARDENING_PASS` |
| 20 | `tests\test_area_de_lsp_dbg.ydv` | `CMP=0 RUN=0` | `AREA_DE_LSP_DBG_PASS` |
| 21 | `tests\test_area_f_qpk_security.ydv` | `CMP=0 RUN=0` | `AREA_F_QPK_SECURITY_PASS` |
| 22 | `examples\real_apps\app01..app13` | `13/13 CMP=0 RUN=0` | `APPS_TOTAL=13 APPS_FAIL=0` |
| 23 | `tests\emit_cross_bins.ydv` & `internal\qadav_native\rsca.ydv` | `CMP=0 RUN=0` | Emitted ELF64 & Mach-O 64 + RSCA self-check |
| 24 | `tools\qadav_release.ydv` build & staging | `CMP=0 RUN=0` | Built `bin\qadav_release.exe` (`33,280 B`), staged `dist/qadav-windows-x64/` (`MANIFEST_SHA3.txt`) |
| 25 | PE32+ ASLR Inspection (`bin\*.exe`) | `OK` | All 8 rebuilt tools verified `DLLCHAR=0x8160` (`HIGH_ENTROPY_VA \| DYNAMIC_BASE \| NX_COMPAT`) |
| 26 | Purity Check (`EXT_CORE_FILES`) | `0` | `EXT_CORE_FILES=0` (`0` C/C++/H/Go/Py/Rs/PS1 files in `compiler/`, `stdlib/`, `tools/`, `internal/`, `.github/`) |
