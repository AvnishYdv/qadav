# Qadav (`.ydv`) — Independent Hardening & Regression Verification Report

**Branch:** `ecosystem-hardening` (re-verified post Stage 7 closure)  
**Host:** Windows x64 (`rustc 1.99.0`, `go1.27.3`, `Python 3.15`)  
**External Core Dependencies:** `0` (`EXT_CORE_FILES=0`: `C=0, C++=0, Go=0, Python=0, Rust=0, PowerShell=0` in `compiler/`, `stdlib/`, `tools/`, `internal/`, `.github/`)

---

## 1. Key Hardening & Regression Evidence (Historical `v2.2.1` + `ecosystem-hardening`)

| Subsystem | Hardened & Verified Behavior |
|---|---|
| Compiler & Float Lexer (`compiler/qyn_native.ydv`) | Overflow-safe `qyn_parse_float_bits` (`0.00000000000000000001` no-hang), `to_i64` IR typing, `raw_ptr` vs `text`, `--check`/`--ir-backend` error rejection, `OSXSAVE+XGETBV` AVX2 probe (`op=29`), `ir_verify` bounds & leak fixes, PE32+ `0x8160` ASLR/DEP (`compiler/` + `qyn_linker.ydv` + `qyn_regalloc.ydv`). |
| Bootstrap & CLI (`tools/qadav_boot.ydv`, `qyn_cli.ydv`, `qpk_cli.ydv`, `qadav_build.ydv`) | SHA-256 CNG-verified `--from-seed` (`1,150,976 B` seed -> `1,185,792 B` fixed-point `Stage1 == Stage2 == Stage3`), `--self-host`, non-clobber `qpk init`, `GetModuleFileNameA` SDK `-I stdlib` discovery from project subdirectories, recursive local import cache invalidation. |
| Stdlib (`stdlib/*.ydv`, `internal/qadav_native/*.ydv`) | `48/48` stdlib `--check` (`FAIL=0`), runtime verification across `qadav_stdlib_verify` (`12/12`), `test_stdlib_audit_mission3`, and `test_area_c_stdlib_hardening` (including `qnmf_cognition.ydv`, `ed25519` CSPRNG+torsion+zeroization, `wots` CSPRNG, `sha3` OOM/free, `INT64_MIN` JSON/CSV/IO); `qadav_dll_exports.ydv --dll` compile check. |
| Package Security, TLS, LSP & Debugger | `qpk` keyring CI-hex + `ROTATED` anti-resurrection + `QPK2` SHA3-256 + `require_signed=1` downgrade block + live Schannel untrusted/wrong-CN TLS cert rejection (`test_area_f_qpk_security.ydv`); `qadav_lsp.exe` (`textDocumentSync:2`, UTF-16, `workspace/symbol`, `>64KB` drain); `qadav_dbg.exe` (`.qdbg v2`, recursive `n`, `bl`/`del`/`clear`). |
| Patents Matrix (`docs/PATENT_IMPLEMENTATION_MATRIX.md`) | Honest audit classification: **16 Verified / 9 Partial / 0 Docs-Only** (`tests/test_25_patents_full.ydv` executes `25/25`, with the 9 Partial entries clearly documented as shared/proxy checks). |

---

## 2. Live Head-to-Head Benchmarks (Historical `v2.2.1` Baseline on Same Host)

> Note: The comparative table below reproduces the verified `v2.2.1` (`6de226d`..`2f50dd9`) 10-run QPC comparative dataset on this Windows x64 host; see `QADAV_FINAL_REGRESSION_EVIDENCE.md` and `independent_review/` for current `ecosystem-hardening` gate re-runs.

| # | Workload | Qadav | Rust (`-O -C target-cpu=native`) | Go (`go1.27.3`) | Verified Checksum / Note |
|---:|---|---:|---:|---:|---|
| 1 | Compile `hello` (us) | **12,752** | 600,531 | 258,132 | Qadav **#1** |
| 2 | Binary Size `hello` (B) | **4,608** | 5,076,820 | 1,857,024 | Qadav **#1** |
| 3 | Cold Start `hello` (us) | **7,352** | 10,307 | 11,916 | Qadav **#1** |
| 4 | `INT50M_DIV` (us) | 19,675 | **13,162** | 59,884 | `CHK=78126125000000` (beats Go 3.0x; Rust faster) |
| 5 | `ArrSum 10M` (us) | **5,288** | 5,835 | 7,552 | `CHK=5114982592` (Qadav **#1**) |
| 6 | `MatMul+ReLU 256x256` (us) | 4,489 | **3,639** | 11,778 | `CHK_I=8659734` (beats Go 2.6x; Rust faster) |
| 7 | `64K FFT` (us) | **3,466** | 3,555 | 3,989 | `RE0_I=-327680` (Qadav **#1**) |
| 8 | `Sort 1M int64` (us) | 40,901 | **30,656** | 245,563 | `OK=1 CHK=5486835376655832404` (beats `< 48 ms` target & Go 6.0x; Rust faster) |
| 9 | `Graph BFS 100k/500k` (us) | 9,501 | 11,528 | **9,053** | `CHK=35647926070` (beats Rust; Go slightly faster) |
| 10 | `QRegion 1M x 32B` (us) | 23,463 | **96** | 2,073 | `CHK=127493856` (checked `QRegion` + `region_reset`; raw bump faster) |
| 11 | `SHA3-256 1 MB` (us) | 4,476 | — | — | `W0=-9198286283976664962` (vs Python/OpenSSL C `3,805 us`) |
| 12 | `4T Atomics 4x100k` (us) | 8,977 | **4,874** | 7,934 | `CHK=400000` (Rust/Go faster) |
| 13 | Multi-Domain App (SHA3 64KB + MM 64x64 + Sort 100k) | **5,389 us / 108,544 B** | 5,678 us / 5,088,723 B | 20,400 us / 2,554,880 B | `SHA_W0=7296495342057578781 MM=41559 SCHK=4597191665840560470` (Qadav **#1** wall & size) |
| 14 | Deep `QNMF-v8+` `N=2048` vs `NativeTransformer` | **65,519 us** | — | — | vs `3,730,860 us` (**56.9x** faster, **262,144x** state ratio) |

---

## 3. All Current Mandatory Release Gates (Re-Verified on `ecosystem-hardening`)

1. **3-Stage Bootstrap (`.\bin\qadav_boot.exe`):** `BOOT_RC=0`, `BOOTSTRAP_STAGE1_EQ_STAGE2_EQ_STAGE3_BYTES:1185792`, SHA3-256 `W0:2212381742745422080` (both `--from-seed` from `1,150,976 B` Stage0 seed and Stage0-independent `--self-host`; tampered `SEED_SHA256.txt` rejected `RC=14`)
2. **CI Suite (`.\bin\qadav_ci_runner.exe`):** `CI_RC=0` (`CI-01..CI-11` ALL PASS; Vulkan `1.3.215` + `SCHANNEL_TLS_LOOPBACK_ROUNDTRIP=OK`)
3. **Stdlib Verification (`.\bin\qadav_stdlib_verify.exe`, `test_stdlib_audit_mission3`, `test_area_c_stdlib_hardening`):** `STDLIB_RC=0` (`12/12` + `48/48 --check` + runtime coverage across all 47 library modules incl. `qnmf_cognition.ydv`, plus `qadav_dll_exports.ydv --dll` compile test)
4. **Real Apps (`examples/real_apps/app01..app13`):** `13/13` PASS (`CMP=0 RUN=0`)
5. **100-Test Baseline (`tests/qadav_100_tests.ydv`):** `T100_CMP=0 RUN=0`, `BASELINE_100_TESTS_SCORE=100/100`
6. **Zero-Loophole Audit (`tests/qadav_zero_loophole_audit.ydv`):** `CMP_RC=0 RUN_RC=0` (`57/57` active gates + `20/20 code=10`)
7. **Pow2 Div (`tests/test_div_pow2.ydv`):** `CMP_RC=0 RUN_RC=0`
8. **QNMF-v6 Finite Diff (`tests/test_qv6_fd.ydv`):** `CMP=0 RUN=0` (`15/15 < 1e-8`)
9. **QNMF-v8 Eval (`tests/qnmf_v8_eval.ydv`):** `CMP=0 RUN=0` (`QV8_FD_15x2_OK=30/30`, `QNMF_V8_ALL_GATES=PASS`, `5/5` internal LM wins vs `NativeTransformer`, `N=2048` internal speedup/state scaling)
10. **QnmfAgent E2E (`tests/test_qnmf_agent_e2e.ydv`):** `CMP_RC=0 RUN_RC=0` (`QAG_E2E_ALL_GATES=PASS`, `0xDEADBEEF` tamper trap)
11. **25 Patents (`tests/test_25_patents_full.ydv`):** `CMP_RC=0 RUN_RC=0` (`PATENTS_25_FULL_PASS=25/25`; honest source audit in `docs/PATENT_IMPLEMENTATION_MATRIX.md`: **16 Verified / 9 Partial / 0 Docs-Only**)
12. **Phase 9 Breakthrough (`tests/test_p9_breakthrough.ydv`):** `CMP=0 RUN=0` (`AMDER_5SEEDS: EASY_ACC=20/20`, `OOD_UNCERTAIN=5/5`)
13. **Areas A/B/C/D/E/F/G, Mission 5/6, LSP, `qpk`, ASLR:** `AREA_A`, `AREA_BG` (incl. `qpk init` non-clobber & subdir `qyn_cli`), `AREA_DE`, `AREA_F` (incl. live Schannel untrusted/wrong-CN TLS rejection), `M5_QPK`, `M6_ECO` all `RC=0`; `EXE_DLLCHAR=0x8160`
14. **Cross-Platform Status:** ELF64 & Mach-O 64 minimal container binaries emit structurally on Windows (`tests/emit_cross_bins.ydv`); target-OS native execution runs in `.github/workflows/ci.yml` (`ubuntu-latest`, `macos-15-intel`).
15. **Purity:** `EXT_CORE_FILES=0`.
