# Qadav (`.ydv`) v2.0.0 — Official Release Notes

## 1. Overview & Language Architecture
Qadav (`.ydv`) v2.0.0 is a **pure-native, self-hosting Windows x86-64 (PE32+) programming language** with **zero external core dependencies** (`C = 0`, `Go = 0`, `Python = 0`, `PowerShell = 0` in `compiler/`, `stdlib/`, `tools/`, `internal/`, and `.github/`):
- **Unified Typed IR & Optimizer (`compiler/qyn_ir.ydv`):** Fixed-point const/copy propagation, algebraic/strength reduction, CFG simplification, CSE, multi-block DCE, loop-invariant code motion (`LICM`), bounds-check elimination (`BCE`), 4x scalar loop unrolling (`ir_opt_unroll4`), and AI-native IR fusion (`T_MATMUL -> T_ADD -> T_RELU` -> `T_FUSED_LINEAR_RELU`).
- **11-GPR Register Allocator & x86-64 Codegen (`compiler/qyn_regalloc.ydv`):** 7 callee-saved (`RBX, RSI, RDI, R12..R15`) + 4 caller-saved (`R8..R11`), `cflg == 8` immediate folding, `LEA` strength reduction, branch fusion, `.data[0]`-cached `CPUID` check, and 4x-unrolled `AVX2` (`YMM0..YMM3` `VPADDQ`/`VADDPD`) reduction (`op=35/36`).
- **Native COFF/PE32+ Linker & Multi-DLL IAT (`compiler/qyn_linker.ydv`, `compiler/qyn_native.ydv`):** 43 Win32 IAT slots across `KERNEL32.dll` (24 slots, including `QueryPerformanceCounter`/`QueryPerformanceFrequency`), `WS2_32.dll` (10 slots), and `Secur32.dll` (9 slots), plus `--dll` PE32+ `.edata` export generation and live `LoadLibraryA`/`GetProcAddress`/`call_ptr`.
- **Developer Toolchain & SDK (`tools/`):** `qyn_native.exe`, `qyn_cli.exe`, `qadav_lsp.exe`, `qadav_dbg.exe`, `qpk.exe`, `qadav_build.exe`, `qadav_boot.exe`, and `qadav_release.exe` (staging `dist/qadav-v2.0.0-windows-x64/` with FIPS-202 `SHA3-256` `MANIFEST_SHA3.txt`).

## 2. Self-Hosting Bootstrap & Integrity
- **3-Stage Pure-Qadav Bootstrap (`bin/qadav_boot.exe`):** `Stage1 == Stage2 == Stage3` byte-for-byte identical at **`1,061,888` bytes** (`[IR-BACKEND] fns=259`).
- **FIPS-202 SHA3-256 Bootstrap Digest Words:**
  - `BOOTSTRAP_SHA3_W0: -1765520486607637376`
  - `BOOTSTRAP_SHA3_W1: -8646027434449507265`
  - `BOOTSTRAP_SHA3_W2: -7705299564826286310`
  - `BOOTSTRAP_SHA3_W3: -7095300604055199195`

## 3. High-Resolution Benchmarks (`QueryPerformanceCounter`, Windows x64)
10-run medians after 2 warmups, identical checksums across Qadav, Rust (`rustc -O`), and Go (`go build`):

| Benchmark | Checksum | Qadav v2.0.0 (`time_now_us`) | Rust (`rustc -O`) | Go (`go build`) |
|---|---|---:|---:|---:|
| `Int50M` | `3750027323152960` | **`76,262 us` (`76.26 ms`)** | `53,842 us` (`53.84 ms`) | `60,985 us` (`60.99 ms`) |
| `ArrSum` | `36695040000` | **`36,867 us` (`36.86 ms`)** | `2,036 us` (`2.04 ms`) | `8,461 us` (`8.46 ms`) |
| `QNMF-v5 N=512` (5 iters) | — | **`156,238 us` (`156.23 ms`)** | — | — |

## 4. Verification Gates (`CI-01..CI-11`, Stdlib, Real Apps & QNMF-v5)
- **Native CI Suite (`bin/qadav_ci_runner.exe`, `CI-01..CI-11`):**
  - `CI-01`: Core language suite (generics, `match`, `Option<T>`, `Result<T,E>`, `MemTracker`, `ProvPtr`, `SafeBuffer`, `QRegion`, `AutoHeap`, 4-thread atomics, defensive patents, QNMF-v5) — **PASS**
  - `CI-02`: All 4 developer tools + `qyn_cli doctor` — **PASS**
  - `CI-03`: 8 negative compile-time diagnostic gates (`rc=2,4,5,10,17,19,21,22`) — **PASS**
  - `CI-04`: Runtime array OOB & `--mem-debug` traps (`rc=99`) — **PASS**
  - `CI-05`: PE32+ `--dll` `.edata` export + `LoadLibraryA`/`GetProcAddress`/`call_ptr(19,23)==42` — **PASS**
  - `CI-06`: Stdlib JSON/CSV & FIPS-202 SHA3-256 KAT — **PASS**
  - `CI-07`: Multi-file imports & circular/missing import diagnostics (`rc=11,12`) — **PASS**
  - `CI-08`: `tools/qadav_build.ydv` native compilation — **PASS**
  - `CI-09`: Optimizer checksums & QNMF-v5 benchmark — **PASS**
  - `CI-10`: Full `WS2_32` HTTP loopback + `Crypt32.dll` ephemeral X.509 cert + `Secur32.dll` Schannel TLS loopback handshake (`ClientHello=153 B`) & bidirectional `EncryptMessage`/`DecryptMessage` (`ENC_C2S=48`, `DEC_C2S=19`, `ENC_S2C=46`, `DEC_S2C=17`) + `Send`/`Sync` (`code=25`) + 4-thread `400k` atomic stress — **PASS**
  - `CI-11`: Pure-Qadav SPIR-V 1.5 binary emitter (`42` words / `168` bytes) + dynamic `vulkan-1.dll` probe (`Intel(R) HD Graphics 520`, `Vulkan 1.3.215`, `vkCreateShaderModule=1`) + AVX2 vector checksum parity (`1476370432`) — **PASS**
- **Standard Library (`bin/qadav_stdlib_verify.exe`):** `12/12` modules verified natively — **PASS**.
- **Real-World Applications (`examples/real_apps/app01..app12`):** `12/12` compiled and executed — **PASS**.
- **QNMF-v5 (`bin/qnmf_v5_eval.exe`):** 5-seed held-out recall `17/20` (`85.0%`), reversal consistency `20/20` (`100.0%`), `RetA` `13/17` (`76.5%`), OOD abstention `5/5` (`100.0%`), `CKPT_CLEAN_OK=1`; `N=512` `8.10x` faster than `NativeTransformer` (`164,951 us` vs `1,335,241 us`).

## 5. Honest Hardware & Platform Boundaries
- **Cross-Platform Emitters (`elf_emitter.ydv`, `macho_emitter.ydv`):** Emitted and magic-verified on Windows; remote Linux (`ubuntu-latest`) and macOS (`macos-15-intel`) execution configured in `.github/workflows/ci.yml`.
- **Hardware-Blocked Items:** Physical multi-node cluster networking and physical QPU (`#20`) remain `HARDWARE_BLOCKED` on a single-host Windows environment (loopback TCP and hardware-neutral quantum simulation `is_hardware_qpu=0` are verified).
- **Optimizer Note:** `ir_opt_inline` / `ir_opt_leaf_save` remain disabled pending multi-argument leaf call-site remapping fixes; `ir_opt_unroll4` and `.data[0]`-cached `CPUID` AVX2 gating are active.
