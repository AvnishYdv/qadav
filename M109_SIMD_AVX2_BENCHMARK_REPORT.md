# M109 SIMD / AVX2 Benchmark Report

- **Methodology (`scripts/test_m109_selfhost_gc_qnmf.ps1`):**
  - Compiled with Unified IR (`--ir-backend`) using `avx2_dot4_f64` (256-bit VEX `vmovupd`/`vmulpd`/`vzeroupper`) vs scalar `ai_dot_scalar_f64`.
  - Verified numerical equivalence (`|scalar - avx2| < 1e-6`) at every size, ran 20 warmup iterations, then timed 5,000 trials via `GetTickCount64` across `N = 64, 256, 1024, 4096`.
- **Measured Results (5,000 trials each):**
  - `N = 64`: AVX2 `0 ms` vs Scalar `16 ms`
  - `N = 256`: AVX2 `0 ms` vs Scalar `16 ms`
  - `N = 1024`: AVX2 `15 ms` vs Scalar `63 ms` (`4.20x` speedup)
  - `N = 4096`: AVX2 `47 ms` vs Scalar `234 ms` (`4.98x` speedup)
- **Additional Check:** `scripts/test_m108_advancements.ps1` `M108-F` verified `VEX_VERIFIED(vmovupd=True, vmulpd=True, vzeroupper=True)` in the generated PE32+ `.exe`.
