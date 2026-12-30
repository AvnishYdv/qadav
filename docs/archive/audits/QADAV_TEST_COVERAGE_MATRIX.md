# Qadav (`.ydv`) — Independent Test & CI Coverage Matrix

**Audit Baseline:** Branch `ecosystem-hardening` (verified live post-remediation)  
**GitHub Actions Workflow Audited:** `.github/workflows/ci.yml` (expanded in this remediation)  

---

## 1. Comprehensive Local vs CI Verification Matrix

| # | Test / Gate Target | Invocation Command | Pre-Edit Live Result | Post-Edit Live Result | In `.github/workflows/ci.yml`? | Honest Classification / Caveat |
|---:|---|---|---|---|---|---|
| 1 | Self-Hosted Bootstrap (`--self-host`) | `.\bin\qadav_boot.exe --self-host` | `rc=0` (`1,183,744 B`) | **`rc=0`** (`Stage1==Stage2==Stage3`, `1,185,792 B`, SHA3 `W0=2212381742745422080`) | **Yes** | Real Win64 3-stage bit-identical fixed point |
| 2 | Cold Seed Bootstrap (`--from-seed`) | `.\bin\qadav_boot.exe --from-seed` | Verified (`49c207b`) | **`rc=0`** (`SEED_SHA256=1`, `Stage2==Stage3=1,185,792 B`) | **Yes** | Also verified in clean `git clone` with empty `bin/` |
| 3 | CI 11-Gate Runner | `.\bin\qadav_ci_runner.exe` | `rc=0` (`CI-01..CI-11`) | **`rc=0`** (`CI-01..CI-11` all pass; `INT50M=56.67ms`, `ARRSUM=1.03ms`, Vulkan `1.3.215`, TLS loopback) | **Yes** | Covers generics, traps, DLL, JSON/CSV/SHA3, imports, AVX2/Vulkan |
| 4 | Stdlib Verify (12 core modules) | `.\bin\qadav_stdlib_verify.exe` | `rc=0` (`12/12`) | **`rc=0`** (`12/12`) | **Yes** | Real Win64 compilation + execution |
| 5 | Zero-Loophole Audit | `.\bin\qadav_zero_loophole_audit.exe` | `rc=0` (`55/55 + 20/20`, pre-rebuild binary) | **`rc=0`** (`57/57 + 20/20` rebuilt from source, `0` crashes/leaks) | **Yes** | Stale pre-rebuild binary missed 2 active gates until rebuilt |
| 6 | Stdlib Type-Check (`48` files) | `bin\qyn_native.exe <f> --check --ir-backend -I stdlib -I internal\qadav_native` | `48/48` `rc=0` | **`48/48` `rc=0`** | **Yes (Added Here)** | Checks syntax/IR-compat; 3 files (`option`, `result`, `set`) <35 lines |
| 7 | `tests/qadav_100_tests.ydv` | `bin\qyn_native.exe tests\qadav_100_tests.ydv ...` | `cmp=0 run=0` (`100/100`) | **`cmp=0 run=0`** (`100/100`) | **Yes** | Baseline language/SIMD suite |
| 8 | `tests/test_area_a_compiler_hardening.ydv` | `... test_area_a_compiler_hardening.ydv ...` | `cmp=0 run=0` | **`cmp=0 run=0`** (includes `1e-20`, `2.5E+2`, `1e309` sci-float tests) | **Yes** | Tests narrowing errors, float parser, `--dll` export |
| 9 | `tests/test_area_bg_build_cli.ydv` | `... test_area_bg_build_cli.ydv ...` | `cmp=0 run=0` | **`cmp=0 run=0`** | **Yes** | `qyn_cli` subdir, `qpk init` non-clobber, `qadav_build` |
| 10 | `tests/test_area_c_stdlib_hardening.ydv` | `... test_area_c_stdlib_hardening.ydv ...` | `cmp=0 run=0` | **`cmp=0 run=0`** | **Yes** | IEEE-754 bits, `INT64_MIN`, `ed25519`, `qnmf_cognition` |
| 11 | `tests/test_area_de_lsp_dbg.ydv` | `... test_area_de_lsp_dbg.ydv ...` | `cmp=0 run=0` | **`cmp=0 run=0`** | **Yes** | JSON-RPC LSP + Win64 HW debugger `.qdbg v2` |
| 12 | `tests/test_area_f_qpk_security.ydv` | `... test_area_f_qpk_security.ydv ...` | `cmp=0 run=0` | **`cmp=0 run=0`** | **Yes** | Revocation, `QPK2`, Schannel wrong-CN/untrusted TLS reject |
| 13 | `tests/test_div_pow2.ydv` | `... test_div_pow2.ydv ...` | `cmp=0 run=0` | **`cmp=0 run=0`** | **Yes (Added Here)** | Signed pow2 division & `INT64_MIN` |
| 14 | `tests/test_semver.ydv` | `... test_semver.ydv ...` | `cmp=0 run=0` (`44/44`) | **`cmp=0 run=0`** (`44/44`) | **Yes (Added Here)** | SemVer 2.0.0 parsing, prerelease, constraints |
| 15 | `tests/test_qv6_fd.ydv` | `... test_qv6_fd.ydv ...` | `cmp=0 run=0` (`15/15 <1e-8`) | **`cmp=0 run=0`** | **Yes (Added Here)** | Analytical BPTT vs finite-difference check |
| 16 | `tests/qnmf_v8_eval.ydv` | `... qnmf_v8_eval.ydv ...` | `cmp=0 run=0` | **`cmp=0 run=0`** (`QNMF_V8_ALL_GATES=PASS`) | **Yes** | `30/30` FD, synthetic `5/5` LM wins, `N=256..2048` scaling |
| 17 | `tests/test_qnmf_agent_e2e.ydv` | `... test_qnmf_agent_e2e.ydv ...` | `cmp=0 run=0` | **`cmp=0 run=0`** (`TOTAL_US=32753`) | **Yes (Added Here)** | `QnmfAgent` E2E + `0xDEADBEEF` tamper trap |
| 18 | `tests/test_p9_breakthrough.ydv` | `... test_p9_breakthrough.ydv ...` | `cmp=0 run=0` | **`cmp=0 run=0`** (`TOTAL_US=27853`) | **Yes (Added Here)** | SGR-SM / AMDER multi-seed experiments + fail-mode `7/16` |
| 19 | `tests/test_25_patents_full.ydv` | `... test_25_patents_full.ydv ...` | `cmp=0 run=0` (`25/25`) | **`cmp=0 run=0`** (`25/25`) | **Yes (Added Here)** | **Caveat:** 16 real + 9 partial/proxy (`2*3*5`, alias reuse) |
| 20 | `tests/test_vulkan_spirv.ydv` | `... test_vulkan_spirv.ydv ...` | `cmp=0 run=0` | **`cmp=0 run=0`** | Indirect (`CI-11`) | Real SPIR-V 1.5 + live host Vulkan probe (`AVX2` parity) |
| 21 | `tests/qadav_tcp_tls_test.ydv` | `... qadav_tcp_tls_test.ydv ...` | `cmp=0 run=0` | **`cmp=0 run=0`** | Indirect (`CI-10`) | Loopback HTTP + Schannel TLS roundtrip |
| 22 | `tests/test_stdlib_audit_mission3.ydv` | `... test_stdlib_audit_mission3.ydv ...` | `cmp=0 run=0` | **`cmp=0 run=0`** | **Yes (Added Here)** | Deep stdlib bounds/domain/container suite |
| 23 | `tests/test_qpk_security_mission5.ydv` | `... test_qpk_security_mission5.ydv ...` | `cmp=0 run=0` | **`cmp=0 run=0`** | **Yes (Added Here)** | `QPK` signing, keyring, rollback, offline guarantees |
| 24 | `tests/test_ecosystem_closure_mission6.ydv` | `... test_ecosystem_closure_mission6.ydv ...` | `cmp=0 run=0` | **`cmp=0 run=0`** | **Yes (Added Here)** | `E2E_01..05` + `ADV_01..11` full pipeline |
| 25 | `examples/real_apps/app01..app13` | `bin\qyn_native.exe <app> ... && <exe>` | `13/13 cmp=0 run=0` | **`13/13 cmp=0 run=0`** | **Yes (Added Here)** | `app04_math_mod.ydv` excluded as imported helper (`rc=13` standalone) |
| 26 | `tests/qnmf_v5_eval.ydv` | `... qnmf_v5_eval.ydv ...` | `cmp=0 run=0` | *(Pre-edit baseline)* | No (Slow/Research) | Ran cleanly at `49c207b` (`TRANSFORMER_US=951937`) |
| 27 | `tests/qnmf_v6_vs_transformer.ydv` | `... qnmf_v6_vs_transformer.ydv ...` | `cmp=0 run=0` | *(Pre-edit baseline)* | No (>2.5m CPU) | Ran cleanly at `49c207b` (~182s CPU, ~95 MB RAM) |
| 28 | `tests/qnmf_v7_supremacy.ydv` | `... qnmf_v7_supremacy.ydv ...` | `cmp=0 run=0` | *(Pre-edit baseline)* | No (>4m CPU, 159MB) | Proved `Transformer` > `QNMF-v7` on `BENCH_A` & `BENCH_B` |
| 29 | `tests/emit_cross_bins.ydv` (Cross-OS CI) | `emit_cross_bins.exe` + `ubuntu-latest`/`macos-15-intel` | `cmp=0 run=0` | **`cmp=0 run=0`** | **Yes** (`codesign --verify` unmasked!) | **Caveat:** Tests handcrafted 12-byte `exit(42)` container only |
| 30 | `internal/qadav_native/*.ydv --check` | `qyn_native.exe <f> --check` | `~20/57 pass` | Same (`agke`/`pcc` split) | No | Archival/experimental divergence vs `stdlib/` (`48/48`) |
