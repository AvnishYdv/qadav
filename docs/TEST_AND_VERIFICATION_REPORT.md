# Qadav (`.ydv`) — `v2.2.0` Commercial Release Verification Report

**Branch:** `main`  
**Host:** Windows x64  
**External Core Dependencies:** `0` (`C=0, Go=0, Python=0, PowerShell=0` in `compiler/`, `stdlib/`, `tools/`, `internal/`, `.github/`)

---

## 1. Security, Compiler, ABI, Linker & Cross-Platform Closure

| Component | Enhancement / Patch | Verification |
|---|---|---|
| `compiler/qyn_native.ydv` | `_ir_be_block` unknown-identifier statement rejection (`code=2`); explicit `to_i64(...)` intrinsic + strict `float64 -> int64` narrowing enforcement (`code=10`); `code=26` escape guard extended to `region_alloc_fast`; `CALL -1` undeclared call guard; `--incremental` `bkey` mixes compiler flags (`--mem-debug`, `--ir-backend`, `--dll`, `--link`). | Stage 3 fixed-point `BOOT_RC=0`, `NARROW_RC=10`, `ESC26_RC=26` |
| `compiler/qyn_regalloc.ydv` | Win64 ABI `float64` parameter prologue save (`XMM0..XMM3` into `[rbp-8-k*8]`) + inline `__chkstk` stack-probe loop for frames `> 4096 B` + dynamic `> 20`-arg `call_ptr` staging. | `CI-01..CI-11` (`CI_RC=0`), `0x8160` EXE/DLL ASLR |
| `compiler/qyn_linker.ydv` | `_coff_link_objects_impl`: inline `<= 8B` COFF symbol names, per-object `.data`/`.rdata` section bases & relocations, `.text`/`.data`/`.rdata`/`.bss` section-symbol handling, `VirtualFree` cleanup. | 2-object COFF link + run (`LNK=0`, `RUN_2OBJ=42`) |
| `internal/qadav_native/macho_emitter.ydv` | Added `__LINKEDIT`, `LC_LOAD_DYLINKER` (`/usr/lib/dyld`), `LC_LOAD_DYLIB` (`/usr/lib/libSystem.B.dylib`), and ad-hoc `LC_CODE_SIGNATURE` (`0xFADE0CC0`/`0xFADE0C02`). | `CROSS_RC=0` (`bin/qadav_macos_hello`) |
| `stdlib/memory.ydv` | Added thread-safe generation-tagged `QSlab` (`slab_new`, `slab_alloc`, `slab_free`, `slab_reset`, `slab_destroy`); `region_alloc_fast` null/bounds/overflow guards; `mem_tracker_new` OOM cleanup. | `MEM_CMP=0`, `MEM_RUN=0`, `ZLA_RC=0` |
| `stdlib/patents_ext.ydv` & `tools/qpk_cli.ydv` | Upgraded FNV-1a to hardware FIPS-202 SHA3-256 (`op=42` `keccak_f1600_hw`); added `#8 MCTP` (SHA3-256 Merkle tree) and `#15 TTPCR` (SHA3-256 witness). | `PATENTS_25_FULL_PASS=25/25`, `QPK tamper RC=1` |
| `tools/qadav_lsp.ydv` | Fixed per-request `VirtualAlloc` leaks with `VirtualFree`. | 8-message JSON-RPC 2.0 session `LSP_8MSG_RC=0` |

---

## 2. All 12 Mandatory Release Gates (Verbatim Exit Codes & Evidence)

1. **3-Stage Self-Hosting Bootstrap (`.\bin\qadav_boot.exe`):** `BOOT_RC=0`, `BOOTSTRAP_STAGE1_EQ_STAGE2_EQ_STAGE3_BYTES:1150976`, SHA3-256 `W0:6002481017326978929`
2. **CI Suite (`.\bin\qadav_ci_runner.exe`):** `CI_RC=0` (`CI-01..CI-11` ALL PASS; `QADAV_MED_INT50M_US:58701`, `QADAV_MED_ARRSUM_US:586`, `SCHANNEL_TLS_LOOPBACK_ROUNDTRIP=OK`, `Intel(R) HD Graphics 520` Vulkan `1.3.215` + AVX2 parity)
3. **Stdlib Verification (`.\bin\qadav_stdlib_verify.exe`):** `STDLIB_RC=0` (`12/12` PASS)
4. **Real Apps (`examples/real_apps/app01..app13`):** `REAL_APPS=13/13` PASS
5. **100-Test Baseline (`tests/qadav_100_tests.ydv`):** `T100_RC=0`, `BASELINE_100_TESTS_SCORE=100/100` (`T51_MATMUL_RELU_US=189`)
6. **Zero-Loophole Audit (`tests/qadav_zero_loophole_audit.ydv`):** `ZLA_RC=0` (`AUDIT_EDGE_PASSED:22`, `AUDIT_NEG_COMPILE_PASSED:18` incl. `code=26`, `AUDIT_TRAPS_PASSED:18`, `STRESS_20X_CODE10_PASS:20` in `203 ms`)
7. **Pow2 Div (`tests/test_div_pow2.ydv`):** `DIV_RC=0`
8. **QNMF-v6 Finite Diff (`tests/test_qv6_fd.ydv`):** `QV6_RC=0` (`15/15 < 1e-8`)
9. **QNMF-v8 Eval (`tests/qnmf_v8_eval.ydv`):** `V8_RC=0` (`QNMF_V8_ALL_GATES=PASS`, `5/5` LM wins vs `NativeTransformer`, `N=2048` `22.4x` speedup / `262144x` state ratio)
10. **QnmfAgent E2E (`tests/test_qnmf_agent_e2e.ydv`):** `AGENT_RC=0` (`QAG_E2E_ALL_GATES=PASS TOTAL_US=49183`)
11. **25/25 Patents Full (`tests/test_25_patents_full.ydv`):** `P25_RC=0` (`PATENTS_25_FULL_PASS=25/25`)
12. **Tools, COFF & ASLR:** `LSP_8MSG_RC=0`, `QPK: init=0 lock=0 verify_ok=0 verify_tamper=1`, `2-obj COFF LNK=0 RUN_2OBJ=42`, `EXE_DLLCHAR=0x8160`, `DLL_DLLCHAR=0x8160`, `HELLO_BYTES=5120`, `COMPILE_HELLO_MS=12.96`

## 3. Live `v2.2.0` Performance Sanity Check
- `INT50M_DIV` (AVX2): `19,329 us` (`CHK=78126125000000`)
- `SHA3-256 1MB` (`op=42` hw): `4,017 us`
- `ArrSum 10M` (`CI-09`): `586 us` (`CHK=36695040000`)
- `MatMul+ReLU` (`T51`): `189 us`
- `Sort 1M int64` (`radix_sort_i64`): `126,240 us` (`OK=1`)

