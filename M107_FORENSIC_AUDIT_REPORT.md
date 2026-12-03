# M107 Forensic Audit Report

**Date:** 2026-12-03  
**Auditor:** Independent Forensic Software Audit (Source + Runtime Execution)

---

## 1. Forensic Findings on Previously Claimed vs Actual State

| Area | Historical / Report Claim | Forensic Reality Observed in M107 | Classification |
|---|---|---|---|
| **Self-Hosting Bootstrap** | `Stage1 == Stage2 == Stage3` (`CE40DAE1...`) | **Verified** (`bootstrap.ps1` produces bit-identical 3-stage PE32+ binaries of `1,055,232 B`). | **Runtime-Verified PASS** |
| **Unified IR Self-Compilation** | Expected `--ir-backend` self-compile | **`SELF_IR_RC=24` reproduced.** `_qyn_is_ir_compatible` (`qyn_native.ydv:8057`) returns `0` because `qyn_native.ydv` declares `pe_set_u16`, `pe_set_u32`, `qadav_file_*`, `qadav_free`, `rt_strlen`, uses `pe_set_u64` without `VirtualFree`, and `qyn_ir_backend_compile_to_pe` (`line 8103`) caps `ft` at `128` funcs / `code_buf` at `128 KB`. | **Partial / Blocked** |
| **SHA3-256 `rol64` & KAT** | `internal/qadav_native/sha3.ydv` | `rol64` (`lines 19-30`) uses `r < 0` carry + `r + r + carry` (mathematically exact, no SAR bug, though not constant-time). `test_sha3_fips202.ps1` passes `7/7` NIST vectors (note: `test_sha3_fips202.ps1` invokes legacy LLVM path, while `test_m102` tests native SHA3-256). | **Source + Runtime Verified** |
| **Linux / macOS Targets** | `elf_emitter.ydv` / `macho_emitter.ydv` | Structurally verified on Windows; `wsl --status` returned `WSL_RC=50` and no macOS host exists. | **Blocked / Unverified** |
| **AVX2 `@vec256`** | `cpuid_leaf7_ebx` (`qyn_native.ydv:3787`) | Implemented only in legacy emitter; Unified IR (`qyn_regalloc.ydv`) emits SSE2 scalar `XMM2..XMM5`. `ai_dot_unrolled4_f64` (`avx2_ai.ydv`) verified on Unified IR (`15 ms` vs `0 ms` scalar at `5k` due to XMM spill). | **Partial** |
| **Distributed AI** | 2-process WinSock2 TCP (`127.0.0.1:18106`) | Genuine 2-process OS IPC verified (`coord=42, worker=0`); multi-machine physical network unavailable here. | **Localhost PASS / Multi-Machine Blocked** |
