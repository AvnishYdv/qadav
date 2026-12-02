# M95 Performance & Resource Report

**Hardware:** Windows 10/11 x64, Intel Core i5-6200U (2C/4T), 8 GB RAM, CPU-only  
**Methodology:** 5 repeated runs per metric; reporting Median, P95, and raw measurements.

| Benchmark | Median | P95 | Raw (5 Runs) | Size / Notes |
|---|---:|---:|---|---|
| **Self-Compile (`compiler/qyn_native.ydv`)** | `548.04 ms` | `551.72 ms` | `548.04, 551.56, 551.72, 515.85, 503.99` | Output `530,944` B |
| **Self-Compile Peak RAM** | `7.97 MB` | `8.46 MB` | `8.46, 7.95, 7.97, 4.9, 8.05` | Well within 8 GB target |
| **`--ir-backend` (50 fns + 7-var spill)** | `67.4 ms` | `77.38 ms` | `72.35, 67.4, 53.4, 41.06, 77.38` | `.obj=4,195 B`, `.exe=5,632 B`, `code=4,108 B` |
| **`--ir-backend` (50 fns) Peak RAM** | `4.81 MB` | `6.62 MB` | `4.81, 2.3, 5.36, 3.33, 6.62` | Includes IR+Opt+RegAlloc+COFF+PE32+ |
| **Incremental Cold (50 fns)** | `18.47 ms` | `27.29 ms` | `27.29, 18.47, 19.2, 18.41, 16.83` | `.qcache` write |
| **Incremental Cache Hit (50 fns)** | `28.48 ms` | `32.07 ms` | `28.48, 32.07, 29.44, 27.67, 25.78` | Note: on tiny 50-fn files, process spawn dominates (~20–30 ms); on 1,000-fn files in M94, cache hit was `49.72 ms` vs `358.03 ms` cold (~7.2x speedup) |
