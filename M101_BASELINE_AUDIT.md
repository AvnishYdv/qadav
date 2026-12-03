# M101 Baseline Audit (Live Repository Verification)

**Audit Date:** 2026-12-03  
**Git HEAD:** `45f0020d2dd5a5d0ec105116af4a82988c7b1fa3` (`main`, synced with `origin/main`)  
**Verified Compiler (`bin/qyn_native.exe`):** `SHA256 = 6AF08D5B9A43F20CE31AB2C3BE3F47A070D2FE72A2FC59A6F75C905C18D1CC0B` (`1,055,232` bytes)

## 1. Live Verification of M100 Claims

| Question | Live Inspection Result | Evidence |
|---|---|---|
| Is Unified IR the production compilation path? | **YES for IR-compatible programs, with legacy pre-pass.** `qyn_compile_source_to_pe_buf_ex` (`compiler/qyn_native.ydv:8734-8746`) runs legacy emission into `pe_buf` first, then calls `qyn_ir_backend_compile_to_pe` whenever `want_ir_be == 1 \|\| _qyn_is_ir_compatible(ctx) == 1` (`is_dll == 0 && is_chk_m == 0 && want_leg == 0`) and sets `inc_ctx+16048 = 2`. | `compiler/qyn_native.ydv:8034-8068, 8734-8746` |
| Can the compiler compile itself through Unified IR? | **NO (`SELF_IR_RC=24`).** Self-compilation via default CLI succeeds using the legacy path (`Stage1==Stage2==Stage3`), whereas `--ir-backend` rejects `qyn_native.ydv` at `_qyn_is_ir_compatible` due to `pe_set_*`, `affirm`/`deny`, patent keywords, and `127`-fn / `680`-inst IR caps. | `M100_QYN_NATIVE_SELF_COMPILATION_REPORT.md` |
| Is legacy emitter retirement real or partial? | **Partial.** Unified IR is default for compatible user programs, but legacy emitter still runs before IR routing and handles `--dll`, `affirm`/`deny`, generic `record<T>`/`variant<T>`, non-`KERNEL32` DLLs, patent keywords, and `qyn_native.ydv` itself. | `compiler/qyn_native.ydv:8034-8068, 8716-8746` |
| Do generics, `variant`/`match`, `float64`/tensor, FFI, and DLL features work on the production path? | Generic `process<T>`, `variant`/`match`, `float64`/XMM/`Tensor2D`, and 12-API `KERNEL32.dll` `declare` FFI work on the default Unified IR path. Generic `record<T>`/`variant<T>`, `--dll` `.edata`, and non-`KERNEL32` DLLs remain on the legacy path. | `scripts/test_m100_unified_completion.ps1`, `scripts/test_m99_variant_match_and_fixes.ps1` |
| Is Stage1/Stage2/Stage3 bootstrap reproducible? | **YES.** `scripts/bootstrap.ps1` enforces `$match123` (`Stage1 == Stage2 == Stage3`), verified at `6AF08D5B...` (`1,055,232` B). | `scripts/bootstrap.ps1`, `M100_FINAL_FORENSIC_CLOSURE_REPORT.md` |
| Do any LLVM, Clang, LLD, GCC, or Rust compiler dependencies remain? | **NO.** Zero LLVM/Clang/LLD/GCC/Rust dependencies in compiler or `Makefile` / `.github/workflows/ci.yml`. Only PowerShell (`scripts/*.ps1`) is used as test/bootstrap orchestration on Windows, and `KERNEL32.dll` is imported at Win32 runtime. | `Makefile`, `.github/workflows/ci.yml`, `compiler/qyn_*.ydv` |

## 2. Optimizer Gaps Identified in `compiler/qyn_ir.ydv` (Target for M101 Phase B)
1. **Single-block gate on Constant/Copy Propagation (`m.block_cnt == 1`):** `compiler/qyn_ir.ydv:249` disables `is_const`, `const_val`, and `copy_of` tracking whenever `m.block_cnt > 1` (all programs with `when`, `cycle`, or `for`).
2. **Single-block gate on Dead-Code Elimination (`m.block_cnt > 1`):** `compiler/qyn_ir.ydv:375` sets `side_fx = 1` for every instruction when `m.block_cnt > 1`, completely disabling DCE in multi-block functions.
3. **CSE Soundness & Fixed-Point Iteration:** Local CSE (`compiler/qyn_ir.ydv:341-364`) does not check whether `js1`, `js2`, or `prev_dst` were redefined between `k` and `j` inside the same basic block, and `ir_optimize` runs only 1 pass instead of iterating to a bounded fixed point.
4. **Missing Algebraic Identities & Peephole Strength Reduction:** `x + 0`, `x - 0`, `x * 1`, `x * 0`, `x / 1`, `x ^ x -> 0`, `x & 0 -> 0` are not simplified; power-of-2 strength reduction only handles `2, 4, 8, 16`.
