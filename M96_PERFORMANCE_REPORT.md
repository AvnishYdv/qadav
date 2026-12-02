# M96 Performance & Resource Report

**Milestone:** M96  
**Hardware:** Windows 10/11 x64, Intel Core i5-6200U (2C/4T), 8 GB RAM  

## 1. 5-Run Measured Benchmarks (M96 vs M95)

| Benchmark | M95 Baseline | M96 Measured | Delta / Notes |
|---|---:|---:|---|
| Self-compile `qyn_native.ydv` (5-run mean) | `548.04 ms` | `569.69 ms` | `+21.65 ms` (+3.95%) |
| Self-compile Peak Working Set | `7.97 MB` | `10.62 MB` | Well within 8 GB RAM target |
| Self-compile Output `.exe` | `530,944 B` | `530,944 B` | Legacy PE emitter fixed size |
| 50-Function IR Compile (5-run mean) | `67.40 ms` (`--ir-backend`) | `95.26 ms` (default CLI) | Includes full COFF `.obj` + PE32+ link |
| 50-Function IR Peak Working Set | `4.81 MB` | `8.95 MB` | `b50_ir.exe = 9,728 B`, `.obj = 8,581 B` (**54.6x smaller** than legacy `530,944 B`) |
| 50-Function `--legacy-emitter` (5-run mean) | N/A | `72.20 ms` / `5.28 MB` | `530,944 B` PE output |
| 3-Stage Bootstrap (`S1==S2==S3`) | N/A | `2,215.72 ms` | Deterministic (`3E66AB39...`) |
| `--incremental` Cache Hit (`test_m94`) | `49.72 ms` | Verified PASS | `cache=True r=(17,17,29)` |
