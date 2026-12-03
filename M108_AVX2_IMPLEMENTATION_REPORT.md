# M108 AVX2 Implementation Report (`stdlib/avx2_ai.ydv` + Unified IR)

**Date:** 2026-12-03

- **Unified IR Opcodes:**
  - `29 = AVX2_CPUID`: `cpuid_leaf7_ebx()` (`53 B8 07 00 00 00 31 C9 0F A2 89 D8 5B`).
  - `30 = AVX2_DOT4_F64`: `avx2_dot4_f64(pa, pb)` emitting `vmovupd ymm1, [rax]` (`C5 FD 10 08`), `vmovupd ymm2, [rcx]` (`C5 FD 10 11`), `vmulpd ymm0, ymm1, ymm2` (`C5 F5 59 C2`), `vextractf128 xmm1, ymm0, 1` (`C4 E3 7D 19 C1 01`), `addpd`, `haddpd`, `vzeroupper` (`C5 F8 77`).
- **Runtime Verification (`test_m108_advancements.ps1` TEST 1, `--ir-backend`):**
  - `HAS_AVX2 = 1`, `n=259` tail-handled equivalence against `ai_dot_scalar_f64` (`diff <= 1e-6`).
  - `10,000` dot products (`n=259`): **`avx_10k_ms = 15 ms` vs `sc_10k_ms = 32 ms` (`2.13x` speedup)**.
  - Raw PE binary scan confirmed `VEX_VMOVUPD=True, VEX_VMULPD=True, VEX_VZEROUPPER=True`.
