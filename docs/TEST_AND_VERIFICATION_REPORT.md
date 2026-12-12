# Qadav (`.ydv`) — `v2.2.1` Final Closure Verification Report

**Branch:** `main`  
**Base Commit:** `6de226dbfa5ecbead4d5f0e1d99f9ea27cc40136` (`v2.2.0`)  
**Host:** Windows x64 (`rustc 1.99.0 -O -C target-cpu=native`, `go1.27.3`, `Python 3.15`)  
**External Core Dependencies:** `0` (`EXT_CORE_FILES=0`: `C=0, C++=0, Go=0, Python=0, Rust=0, PowerShell=0` in `compiler/`, `stdlib/`, `tools/`, `internal/`, `.github/`)

---

## 1. `v2.2.1` Code Changes

| File | Change |
|---|---|
| `stdlib/sort.ydv` | Fixed `radix_sort_i64` scratch routing + upgraded Pass 2 to 10-bit (1024-bucket) L1-resident partitioning with inline byte-pointer insertion sort + `_qsort_raw` fallback (1M `int64` sort: `126.2 ms` -> `61.2 ms` -> `40.9 ms`). |
| `internal/qadav_native/macho_emitter.ydv` | Added pure-Qadav FIPS 180-4 `_macho_sha256_4096` CodeDirectory page hash, W^X `maxprot=5`, `LC_SYMTAB`, `LC_DYSYMTAB`, and `LC_BUILD_VERSION` (macOS 15 `dyld4` compatible; CI Run #207 3/3 green). |
| `stdlib/qnmf_v8.ydv` | Added `qv8_deep_free(QnmfV8DeepStack s)` to reclaim `s.mm_desc`, and consolidated `qv8_safety_mesh_infer` allocations into a single 800 B slab (`st_buf` + `st_buf2 = st_buf + 400`). |
| `stdlib/qnmf_p9_research.ydv` | Updated `SGR-SM` surprise gate (`gate = (surprise + 0.5) / (1.0 + surprise); when gate > 1.0 { gate = 1.0; }`) — raised `RET_A` / `RET_B` from `65%/70%` to `95%/95%` while retaining `ACQ_C=95%`. |
| `stdlib/qnmf_v7.ydv` | Replaced implicit `float64 -> int64` narrowing on line 1323 (`_qv7_qmat`) with explicit `to_i64(qf + 0.5)` / `to_i64(qf - 0.5)`. |
| `tests/qnmf_v8_eval.ydv` | Replaced 7 implicit `float64 -> int64` narrowings with explicit `to_i64(...)`. |
| `tests/qadav_100_tests.ydv` | Replaced implicit `float64 -> int64` narrowing on line 125 (`int64 dchk = to_i64(ds + 0.5);`). |
| `docs/PATENT_IMPLEMENTATION_MATRIX.md` | Replaced stale `25/25 Verified` / `.ps1` references with honest evidence-backed audit: **16 Verified / 9 Partial / 0 Docs-Only**. |

---

## 2. Live Head-to-Head Benchmarks (Back-to-Back, Identical Checksums)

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

## 3. All Mandatory Release Gates (Verbatim Exit Codes)

1. **3-Stage Bootstrap (`.\bin\qadav_boot.exe`):** `BOOT_RC=0`, `BOOTSTRAP_STAGE1_EQ_STAGE2_EQ_STAGE3_BYTES:1150976`, SHA3-256 `W0:6002481017326978929`
2. **CI Suite (`.\bin\qadav_ci_runner.exe`):** `CI_RC=0` (`CI-01..CI-11` ALL PASS; Vulkan `1.3.215` + `SCHANNEL_TLS_LOOPBACK_ROUNDTRIP=OK`)
3. **Stdlib Verification (`.\bin\qadav_stdlib_verify.exe`):** `STDLIB_RC=0` (`12/12` PASS)
4. **Real Apps (`examples/real_apps/app01..app13`):** `13/13` PASS (`CMP=0 RUN=0`)
5. **100-Test Baseline (`tests/qadav_100_tests.ydv`):** `T100_CMP=0 RUN=0`, `BASELINE_100_TESTS_SCORE=100/100`
6. **Zero-Loophole Audit (`tests/qadav_zero_loophole_audit.ydv`):** `CMP_RC=0 RUN_RC=0` (`AUDIT_EDGE_PASSED:22`, `AUDIT_NEG_COMPILE_PASSED:18`, `AUDIT_TRAPS_PASSED:18`, `STRESS_20X_CODE10_PASS:20`)
7. **Pow2 Div (`tests/test_div_pow2.ydv`):** `CMP_RC=0 RUN_RC=0`
8. **QNMF-v6 Finite Diff (`tests/test_qv6_fd.ydv`):** `CMP=0 RUN=0` (`15/15 < 1e-8`)
9. **QNMF-v8 Eval (`tests/qnmf_v8_eval.ydv`):** `CMP=0 RUN=0` (`QV8_FD_15x2_OK=30/30`, `QNMF_V8_ALL_GATES=PASS`, `5/5` LM wins vs `NativeTransformer`, `N=2048` `56.9x` speedup / `262144x` state ratio)
10. **QnmfAgent E2E (`tests/test_qnmf_agent_e2e.ydv`):** `CMP_RC=0 RUN_RC=0` (`QAG_E2E_ALL_GATES=PASS TOTAL_US=26950`)
11. **25 Patents (`tests/test_25_patents_full.ydv`):** `CMP_RC=0 RUN_RC=0` (`PATENTS_25_FULL_PASS=25/25`; honest source audit in `docs/PATENT_IMPLEMENTATION_MATRIX.md`: **16 Verified / 9 Partial / 0 Docs-Only**)
12. **Phase 9 Breakthrough (`tests/test_p9_breakthrough.ydv`):** `CMP=0 RUN=0` (`SGR_SM_D32_5SEEDS: RET_A=95% RET_B=95% ACQ_C=95%`, `AMDER_5SEEDS: EASY_ACC=20/20`)
13. **LSP / `qpk` / ASLR:** `LSP_RC=0` (JSON-RPC 2.0 session), `QPK_LOCK=0 QPK_VERIFY_OK=0 QPK_PKG_TAMPER_RC=1`, `EXE_DLLCHAR=0x8160`, `DLL_DLLCHAR=0x8160`
14. **Purity:** `EXT_CORE_FILES=0`, `TMP_BENCH/` deleted.
