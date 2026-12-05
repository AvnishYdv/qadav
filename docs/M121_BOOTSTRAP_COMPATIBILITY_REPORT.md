# M121-H — Bootstrap & Compiler Integrity Report

**Date:** 2026-12-05  
**Source:** `compiler/qyn_native.ydv`  
**Compiler Function Count:** `[IR-BACKEND] fns=252`

## 1. Three-Stage Self-Hosting Bootstrap (`scripts/bootstrap.ps1`)

- **Stage 0 Seed:** `bootstrap/stage0/qyn_stage0_seed.exe` (`SHA256=99F36A5A1189822ECBFDA6F3320FC35CBB85886D1BE9C073D1FD43D67F00BE36`, `1,155,584 B`)
- **Stage 1:** `SHA256=012384975A4ABE076480F6AB3E0F70257EC57C652ADBA2ECCE884EA10CF91743`, `1,199,616 B`, `7269.13 ms`
- **Stage 2:** `SHA256=012384975A4ABE076480F6AB3E0F70257EC57C652ADBA2ECCE884EA10CF91743`, `1,199,616 B`, `7480.82 ms`
- **Stage 3:** `SHA256=012384975A4ABE076480F6AB3E0F70257EC57C652ADBA2ECCE884EA10CF91743`, `1,199,616 B`, `7104.61 ms`
- **Fixed-Point Verdict:** `Stage2==Stage3=True | Stage1==Stage2==Stage3=True`

## 2. Compatibility Verification

- Unified IR (`--ir-backend`) remains the default backend with zero legacy-emitter fallback.
- Generic `>>` / `>>>` (`test_m119_parity` `11/11`), unbraced `match` & `stdlib/option.ydv`, and `test_m118_generics_parity` (`5/5`) all pass.
- Normal build (`A_Normal`) emits zero `--mem-debug` guard instructions; `--mem-debug` (`B_MemDebug`) emits null, negative-offset, and `ptr + off` overflow guards (`rc=99`).
