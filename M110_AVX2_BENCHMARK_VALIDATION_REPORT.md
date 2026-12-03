# M110 AVX2 Benchmark Validation Report

- **Methodology (`scripts/test_m110_dll_gc_ckpt_avx2.ps1`):**
  - Compiled via Unified IR (`--ir-backend`) with runtime `ai_has_avx2()` CPUID check, numerical equivalence check (`|scalar - avx2| < 1e-6`), 50 warmup iterations, and **3 alternating-order batches** (AVX2-first vs Scalar-first) of `20,000` trials (`N=64, 259`) and `10,000` trials (`N=1024, 4096`) to eliminate `0 ms` floor and order bias.
- **Measured Results (Sum of 3 Batches):**
  - `N=64` (`3x20000 = 60,000` calls): AVX2 `47 ms` vs Scalar `63 ms` (`1.34x`)
  - `N=259` (unaligned tail, `60,000` calls): AVX2 `46 ms` vs Scalar `219 ms` (`4.76x`)
  - `N=1024` (`3x10000 = 30,000` calls): AVX2 `62 ms` vs Scalar `423 ms` (`6.82x`)
  - `N=4096` (`3x10000 = 30,000` calls): AVX2 `265 ms` vs Scalar `1953 ms` (`7.37x`)
- **Historical Results Preserved:** M108-F (`2.13x`, `VEX_VERIFIED`) and M109-G (`4.98x` at `N=4096`).
