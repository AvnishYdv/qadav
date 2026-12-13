# Qadav Regression Evidence Index (Post-Mission 6 Compiler Rebuild)

All commands below were executed on Windows x64 after rebuilding `bin/qyn_native.exe` (`1,165,824` bytes) from the final `compiler/qyn_native.ydv` containing the 19-byte `_start` -> `ExitProcess` entry stub, and after updating `tools/qpk_cli.ydv` and `tools/qadav_boot.ydv`.

---

## 1. Purity & Entry-Stub Verification

| Check | Exact Command | Exact Output / Exit Code |
|---|---|---|
| Zero external core deps | `Get-ChildItem -Recurse -File compiler,stdlib,tools,internal,.github -Include *.c,*.cpp,*.cc,*.h,*.hpp,*.go,*.py,*.rs,*.ps1` | `EXT_CORE_FILES=0` |
| PE32+ `_start` entry stub (`bin\qpk.exe`) | PE header inspection of `AddressOfEntryPoint` | `ENTRY_RVA=0x5D284 ENTRY_OFF=0x5C484 STUB=48 83 EC 28 E8 97 BD FF FF 89 C1 FF 15 EB 4D 00 00 0F 0B` |
| 40x process exit hang stress test | `40x Start-Process .\bin\qpk.exe cache bad` (`3000 ms` timeout each) | `STRESS_40_RAN=40 STRESS_40_HANGS=0 STRESS_40_BAD_RC=0` (all 40 exited `1` with zero hangs) |

---

## 2. Bootstrap & CI Gate Results

| Gate | Command | Key Raw Output | Exit Code |
|---|---|---|---|
| **Stage0 Cold-Start Bootstrap** | `bootstrap\stage0\qyn_stage0_seed.exe tools\qadav_boot.ydv -I internal\qadav_native --ir-backend -o bin\qadav_boot.exe` then `.\bin\qadav_boot.exe --from-seed` | `BOOTSTRAP_STAGE1_BYTES:1165824`, `BOOTSTRAP_STAGE2_EQ_STAGE3_BYTES:1165824`, `BOOTSTRAP_STAGE1_NE_STAGE2_SEED_DELTA:1`, `BOOTSTRAP_SHA3_W0:-6253880992136035351` | `0` |
| **Stage0-Free Self-Host Bootstrap** | `.\bin\qyn_native.exe tools\qadav_boot.ydv -I internal\qadav_native --ir-backend -o bin\qadav_boot.exe` then `.\bin\qadav_boot.exe --self-host` | `BOOTSTRAP_STAGE1_EQ_STAGE2_EQ_STAGE3_BYTES:1165824`, `[OK] Pure-Qadav Stage0-independent 3-stage bootstrap fixed-point verified (ZERO Stage0 invoked).` | `0` |
| **CI Runner (`CI-01..CI-11`)** | `.\bin\qyn_native.exe tests\qadav_ci_runner.ydv --ir-backend -o bin\qadav_ci_runner.exe` then `.\bin\qadav_ci_runner.exe` | `[PASS] CI-01..CI-11`, `[OK] ALL PURE-QADAV CI GATES PASSED (ZERO POWERSHELL)` | `0` |
| **Core Stdlib 12/12** | `.\bin\qyn_native.exe tests\qadav_stdlib_verify.ydv -I stdlib --ir-backend -o bin\qadav_stdlib_verify.exe` then `.\bin\qadav_stdlib_verify.exe` | `[PASS] ALL 12 STDLIB MODULES VERIFIED NATIVELY` | `0` |
| **Cross-Platform Emitters** | `.\bin\qyn_native.exe tests\emit_cross_bins.ydv -I internal\qadav_native --ir-backend -o bin\emit_cross_bins.exe` then `.\bin\emit_cross_bins.exe` | `[PASS] Emitted bin/qadav_linux_hello (ELF64) and bin/qadav_macos_hello (Mach-O 64)` | `0` |

---

## 3. Comprehensive Verification, Security, Language, AI & Example Suites

| Suite | Build Command / Flags | Key Raw Output | Exit Code |
|---|---|---|---|
| **Mission 6 Closure (`E2E_01..05`, `ADV_01..11`)** | `tests\test_ecosystem_closure_mission6.ydv --ir-backend` | `[PASS] E2E_01..E2E_05`, `[PASS] ADV_01..ADV_11`, `MISSION6_ECOSYSTEM_CLOSURE_ALL_PASS` | `0` |
| **Mission 5 QPK Security (11 tests + Ed25519)** | `tests\test_qpk_security_mission5.ydv -I tools -I stdlib -I internal\qadav_native --ir-backend` | `[PASS] ED25519_KAT`, `T01..T12`, `REMOTE_INSTALL`, `QPK_MISSION5_ALL_11_SECURITY_TESTS_PASS` | `0` |
| **Mission 3 Stdlib Audit (`47`-module check)** | `tests\test_stdlib_audit_mission3.ydv -I stdlib -I internal\qadav_native --ir-backend` | `[IR-BACKEND] fns=456`, `STDLIB_MISSION3_AUDIT_PASS=ALL_SECTIONS` | `0` |
| **100-Test Competitive Baseline** | `tests\qadav_100_tests.ydv -I stdlib -I internal\qadav_native --ir-backend` | `BASELINE_100_TESTS_SCORE=100/100` | `0` |
| **Zero-Loophole Security & Fuzz Audit** | `tests\qadav_zero_loophole_audit.ydv -I stdlib -I internal\qadav_native --ir-backend` | `AUDIT_EDGE_PASSED:22`, `AUDIT_NEG_COMPILE_PASSED:18`, `AUDIT_TRAPS_PASSED:18`, `STRESS_20X_CODE10_PASS:20`, `[OK] ZERO-LOOPHOLE AUDIT PASSED` | `0` |
| **25 Defensive Patents Full Gate** | `tests\test_25_patents_full.ydv -I stdlib -I internal\qadav_native --ir-backend` | `PATENTS_25_FULL_PASS=25/25` | `0` |
| **Signed Power-of-2 Division** | `tests\test_div_pow2.ydv -I stdlib --ir-backend` | `DIVPOW2_BUILD_EC=0`, `DIVPOW2_RUN_EC=0` | `0` |
| **QNMF-v6 Finite Difference (`< 1e-8`)** | `tests\test_qv6_fd.ydv -I stdlib --ir-backend` | `[PASS] ALL 15 QNMF-V6 PARAMETER GROUPS VERIFIED < 0.00000001 FINITE DIFFERENCE` | `0` |
| **QNMF-v8+ Evaluation Suite** | `tests\qnmf_v8_eval.ydv -I stdlib -I internal\qadav_native --ir-backend` | `QV8_FD_15x2_OK=30/30`, `QV8_AXIS5_3HOP_REV_SEEDS=5`, `QV8_CONTINUAL_RETENTION=5`, `QV8_LM_5SEED_WINS_VS_TF=5`, `QNMF_V8_ALL_GATES=PASS` | `0` |
| **QNMF Cognitive Agent E2E** | `tests\test_qnmf_agent_e2e.ydv -I stdlib -I internal\qadav_native --ir-backend` | `QAG_MULTIHOP_REV=4/4 PASS`, `QAG_UNLEARN_REVOKED=0%_RETAINED=100% PASS`, `QAG_ECRA_OOD_ABSTAIN=4/4`, `0xDEADBEEF` traps, `QAG_E2E_ALL_GATES=PASS TOTAL_US=31542` | `0` |
| **Real Applications (`app01..app13`)** | `-I stdlib -I internal\qadav_native --ir-backend` on each `examples\real_apps\app*.ydv` | `13/13` standalone apps compiled and exited `0` (`app04_math_mod.ydv` is a library module imported by `app04_imports_modules.ydv`, not a standalone binary) | `0` (13/13) |
