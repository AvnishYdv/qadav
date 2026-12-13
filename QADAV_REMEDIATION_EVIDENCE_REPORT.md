# Qadav (`.ydv`) — Forensic Remediation & Evidence Report

**Scope:**  
1. Live fixes executed during this forensic audit (`compiler/qyn_native.ydv`, `.github/workflows/ci.yml`, `tests/test_area_a_compiler_hardening.ydv`, and root/docs synchronization).  
2. Re-validated prior `ecosystem-hardening` commits (`b068f95`..`49c207b`).  

---

## 1. Audit Remediations Applied & Verified Live

| Target Defect | Exact Files Changed | Technical Root Cause & Change Summary | Post-Edit Verification Evidence (Exact Outputs) |
|---|---|---|---|
| **C-01: Missing Scientific Float Literals** | `compiler/qyn_native.ydv` (`qyn_lex` + `qyn_parse_float_bits`), `tests/test_area_a_compiler_hardening.ydv` | `qyn_lex` stopped number tokens at digits or `.digits`, mislexing `1e309` as undeclared identifier `e309` and rejecting `1e-5` / `1.0e-5`. Added unambiguous exponent lexing (`digit[.<digits>](e\|E)[+ \| -]digits`) and decimal exponent accumulation in `qyn_parse_float_bits`. Added `1e-20`, `2.5E+2`, and `1e309` Inf checks to `test_area_a_compiler_hardening.ydv`. | `bin\qadav_boot.exe --from-seed` -> `EXIT=0` (`Stage2==Stage3=1185792 B`, SHA3 `2212381742745422080`); `bin\qadav_boot.exe --self-host` -> `EXIT=0` (`Stage1==Stage2==Stage3=1185792 B`, `fns=279`); `test_area_a_compiler_hardening.ydv` -> `AREA_A_COMPILER_HARDENING_PASS`, `RC=0`. |
| **C-02: Missing `@fn_addr` in `_qyn_is_ir_compatible`** | `compiler/qyn_native.ydv:9005` | Programs declaring `declare i64 @fn_addr(...)` triggered `ir_compat=0`, causing `--check --ir-backend` to fail with `code=24` while plain compile silently fell back to the legacy backend (`mix7=0` on Win64 mixed-arg `call_ptr`). Added `"fn_addr"` (`7` bytes) to the IR compatibility whitelist. | `p29_call_ptr_mixed_f64.ydv` `--check --ir-backend` -> `P29_CHK_IR_RC=0`; compile + run -> `[IR-BACKEND] fns=2`, `mix7=116`, `P29_RUN_RC=0`. |
| **CI-01 & CI-02: Unmask `codesign --verify` + Expand Windows CI** | `.github/workflows/ci.yml` | Line 123 masked Mach-O signature verification via `codesign --verify --verbose=4 bin/qadav_macos_hello \|\| true`. Removed `\|\| true` so signature verification fails strictly. Added missing suites (`test_div_pow2`, `test_semver`, `test_qv6_fd`, `test_qnmf_agent_e2e`, `test_p9_breakthrough`, `test_25_patents_full`, `test_stdlib_audit_mission3`, `test_qpk_security_mission5`, `test_ecosystem_closure_mission6`), `48/48` `stdlib/*.ydv --check --ir-backend`, and `13/13` `examples/real_apps/`. | All added commands verified locally with `fail=0` (`POST_EDIT_STDLIB_CHK: total=48 fail=0`, `POST_EDIT_SUITES: total=19 fail=0`, `POST_EDIT_REAL_APPS: total=13 fail=0`). *Note: GitHub `ubuntu-latest`/`macos-15-intel` execution of this edited `.yml` awaits push/CI trigger.* |
| **DOC-01: Stale Byte Sizes, Counts & Overclaimed Scores** | Root `QADAV_*.md` reports, `docs/TEST_AND_VERIFICATION_REPORT.md` | Synchronized stale `1,165,824 B` / `1,183,232 B` / `1,183,744 B` compiler sizes and pre-rebuild `55/55` ZLA counts to rebuilt live `1,185,792 B` and `57/57 + 20/20`, replaced unsubstantiated `99%+` scores with auditable `82.80%` formula, and documented open `REM-01`..`REM-11`. | Rebuilt all 8 tools (`0x8160`), ran `qadav_release.exe` (`RELEASE_PKG_RC=0`), ran clean `git clone` (`CLEAN_CLONE_RESULT: boot_cmp=0 from_seed=0 area_a_cmp=0 area_a_run=0`), confirmed `EXT_CORE_FILES=0`. |

---

## 2. Clean-Clone & Standalone SDK Evidence (`post-edit`)

- **Clean `git clone --no-hardlinks` (empty `bin/`, overlaid workspace edits):**
  - `bootstrap\stage0\qyn_stage0_seed.exe tools\qadav_boot.ydv -I internal\qadav_native --ir-backend -o bin\qadav_boot.exe` -> `boot_cmp=0`
  - `bin\qadav_boot.exe --from-seed` -> `from_seed=0` (`BOOTSTRAP_SEED_SHA256_VERIFIED:1`, `BOOTSTRAP_STAGE2_EQ_STAGE3_BYTES:1185792`, `BOOTSTRAP_SHA3_W0:2212381742745422080`)
  - `test_area_a_compiler_hardening.ydv` -> `area_a_cmp=0`, `area_a_run=0` (`AREA_A_COMPILER_HARDENING_PASS`)
- **All 8 Rebuilt Binaries & ASLR (`DllChars=0x8160`):**
  - `bin\qyn_native.exe`: `1,185,792 B` (`0x8160`)
  - `bin\qadav_boot.exe`: `57,344 B` (`0x8160`)
  - `bin\qadav_build.exe`: `39,936 B` (`0x8160`)
  - `bin\qyn_cli.exe`: `46,080 B` (`0x8160`)
  - `bin\qadav_lsp.exe`: `115,200 B` (`0x8160`)
  - `bin\qadav_dbg.exe`: `73,216 B` (`0x8160`)
  - `bin\qpk.exe`: `413,696 B` (`0x8160`)
  - `bin\qadav_release.exe`: `33,280 B` (`0x8160`)
- **Core Purity:** `EXT_CORE_FILES=0`.
