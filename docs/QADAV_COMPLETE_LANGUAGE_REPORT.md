# Qadav (.ydv) — Complete Programming Language & Ecosystem Report

## 1. Executive Summary
Qadav (`.ydv`) is a self-hosted, pure-native Windows x86-64 (PE32+) programming language with its own lexer, parser, semantic/borrow/`Send`/`Sync` checker, Unified Typed IR (`compiler/qyn_ir.ydv`), 7-GPR linear-scan register allocator + optimizing x86-64 code generator (`compiler/qyn_regalloc.ydv`), COFF `.obj` emitter & multi-DLL PE32+ linker (`compiler/qyn_linker.ydv`), 3-stage pure-Qadav bootstrap (`tools/qadav_boot.ydv`), native CI runner (`tests/qadav_ci_runner.ydv`), standard library (`stdlib/*.ydv`), and developer toolchain (`qyn_cli`, `qadav_lsp`, `qadav_dbg`, `qpk`, `qadav_build`), requiring **zero** external compilers (no C/C++/Rust/Go/Python/LLVM/Clang/LLD) and **zero** PowerShell scripts in active production/CI paths.

## 2. Major Capabilities Implemented
1. **Unified IR Optimizer & Codegen (`compiler/qyn_ir.ydv`, `compiler/qyn_regalloc.ydv`, `compiler/qyn_native.ydv`):**
   - Expanded callee-saved GPR pool from 5 to 7 (`RBX, RSI, RDI, R12, R13, R14, R15`).
   - Added `cflg == 8` immediate operand folding (`imm32` ALU/CMP), 3-address register-direct ALU, `LEA` strength reduction (`*3`, `*5`, `*9`), `CMP_LT/CMP_EQ + BR_COND` fusion, and direct-register `SHL/SHR`.
2. **Multi-DLL Unified IR IAT & Legacy Emitter Retirement (`compiler/qyn_regalloc.ydv`, `compiler/qyn_linker.ydv`, `compiler/qyn_native.ydv`):**
   - Expanded PE32+ `.idata` to 2048 B with 43 IAT slots across 3 DLLs: `KERNEL32.dll` (24 slots, including `QueryPerformanceCounter` & `QueryPerformanceFrequency`), `WS2_32.dll` (10 slots), and `Secur32.dll` (9 slots), plus matching COFF symbols (`0..45`, including `.data` at sym `45`).
   - Added `time_now_us()` (`stdlib/time.ydv`), `.data[0]`-cached `CPUID` AVX2 check, and `ir_opt_unroll4` 4x scalar loop unrolling (`ir_opt_inline` safely disabled).
   - Verified `tests/qadav_tcp_tls_test.ydv` 100% under `--ir-backend` (`WS2_32` HTTP loopback + `Crypt32.dll` ephemeral X.509 cert + `Secur32` Schannel full TLS handshake & `EncryptMessage`/`DecryptMessage` roundtrip).
3. **Safety, Concurrency & GPU Compute (`compiler/qyn_native.ydv`, `internal/qadav_native/vulkan_gpu.ydv`):**
   - Cross-function mutable alias borrow conflict (`code=19`) and compile-time `Send`/`Sync` check (`code=25`) rejecting mutable `array<T>` / `record` arguments to `CreateThread`.
   - Pure-Qadav SPIR-V 1.5 compute shader emitter (`42` words / `168` B) + dynamic `vulkan-1.dll` probe (`Intel(R) HD Graphics 520`, `Vulkan 1.3.215`, `vkCreateShaderModule=1`) + AVX2 CPU fallback parity (`CI-11`).
4. **Cross-Platform Binary Emitters, SDK Packager & CI (`.github/workflows/ci.yml`, `tests/emit_cross_bins.ydv`, `tools/qadav_release.ydv`):**
   - Native Windows emitter test producing `bin/qadav_linux_hello` (`8,192 B`, ELF64 `7F 45 4C 46`) and `bin/qadav_macos_hello` (`4,096 B`, Mach-O 64 `CF FA ED FE`), wired into GitHub Actions `verify-linux-elf64` (`ubuntu-latest`) and `verify-macos-macho64` (`macos-15-intel`).
   - Pure-Qadav `bin/qadav_release.exe` stages `dist/qadav-v2.0.0-windows-x64/` with FIPS-202 `SHA3-256` `MANIFEST_SHA3.txt`.

## 3. Fair Performance Benchmarks (10-Run Medians after 2 Warmups, Windows x64, `QueryPerformanceCounter`)
| Benchmark | Qadav Pre-Opt | Qadav `5c3c424` | Qadav v2.0.0 (`time_now_us`) | Rust (`rustc -O`) | Go (`go build`) |
|---|---:|---:|---:|---:|---:|
| `Int50M` (`chk=3750027323152960`) | 391 ms | 235 ms | **77,409 us (77.40 ms)** | 53,842 us (53.84 ms) | 60,985 us (60.99 ms) |
| `ArrSum` (`chk=36695040000`) | 93 ms | 47 ms | **34,359 us (34.35 ms)** | 2,036 us (2.04 ms) | 8,461 us (8.46 ms) |
| `QNMF-v5 N=512` (5 iters) | 235 ms | 188 ms | **153,284 us (153.28 ms)** | — | — |

## 4. QNMF-v5 5-Seed Evaluation & Transformer Comparison (`tests/qnmf_v5_eval.ydv`)
- **5-Seed (`42, 1337, 2026, 777, 9999`) Held-Out & Continual Metrics:**
  - Held-out associative recall: `17/20 = 85.0%` (`4/4`, `3/4`, `4/4`, `3/4`, `3/4`)
  - Reversal invariance consistency: `20/20 = 100.0%` (`4/4` on all 5 seeds)
  - Continual retention (`RetA`): `13/17 = 76.5%` (`3/4`, `2/3`, `3/4`, `3/3`, `2/3`)
  - OOD margin abstention: `5/5 = 100.0%`; checkpoint clean load: `CKPT_CLEAN_OK=1`
- **QNMF-v5 vs `NativeTransformer` (`D=32`, `time_now_us`):**
  - `N=128` (20 iters): `184,783 us` vs `485,726 us` (**2.63x faster**)
  - `N=256` (10 iters): `162,032 us` vs `690,712 us` (**4.26x faster**)
  - `N=512` (5 iters): `164,951 us` vs `1,335,241 us` (**8.10x faster**)

## 5. Gate Matrix
| Gate | Status | Evidence |
|---|---|---|
| Pure-Qadav 3-Stage Bootstrap | **PASS** | `bin\qadav_boot.exe` (`Stage1 == Stage2 == Stage3`) |
| Native CI Suite (`CI-01..CI-11`) | **PASS** | `bin\qadav_ci_runner.exe` (`--ir-backend`, zero PowerShell, includes Schannel TLS roundtrip & Vulkan SPIR-V 1.5) |
| Stdlib Verification (12 Modules) | **PASS** | `bin\qadav_stdlib_verify.exe` (`[PASS] ALL 12 STDLIB MODULES VERIFIED NATIVELY`) |
| Real-World Apps (`app01..app12`) | **PASS** | `12/12` compiled and executed natively via `--ir-backend` |
| QNMF-v5 5-Seed + Transformer Bench | **PASS** | `bin\qnmf_v5_eval.exe` (`--ir-backend`, `exit=0`) |
| Cross-Platform ELF64 / Mach-O 64 | **PARTIAL** | Emitted & magic-verified on Windows (`tests/emit_cross_bins.ydv`); remote Linux/macOS execution configured in `.github/workflows/ci.yml` |
| Physical Multi-Node Cluster & QPU `#20` | **HARDWARE_BLOCKED** | Single-host Windows environment; loopback TCP & hardware-neutral quantum sim (`is_hardware_qpu=0`) verified |
