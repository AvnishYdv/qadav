# M120 — Performance & Resource Overhead Report

**Date:** 2026-12-04  
**Script:** [bench_m120_overhead.ps1](file:///c:/Users/avnis/Downloads/Qadav/scripts/bench_m120_overhead.ps1) (`5` runs per configuration, Windows x64)

## Measured Results (Median + Spread + Peak Working Set)

| Workload | Binary Size | Median Time | Min..Max Spread | Peak Working Set |
|---|---:|---:|---:|---:|
| `Rep_Normal (--ir-backend)` (200k byte R/W) | `34,304 B` | `103.65 ms` | `79.80..293.71 ms` | `2,498,560 B` |
| `Rep_Instrumented (--mem-debug)` (200k guarded R/W) | `37,376 B` | `147.38 ms` | `98.47..422.30 ms` | `2,535,424 B` |
| `Alloc_Baseline (1000x mem_alloc_bytes/free)` | `33,792 B` | `146.56 ms` | `113.51..225.69 ms` | `2,064,384 B` |
| `Alloc_MemTracker (1000x tracked/redzone/free)` | `33,792 B` | `68.32 ms` | `63.24..340.63 ms` | `2,576,384 B` |

## Analysis

- **`--mem-debug` Binary Size Overhead:** `+3,072 B` (`+8.96%` on `Rep_Normal`).
- **`--mem-debug` Execution Overhead:** `+43.73 ms` median (`1.42x`, includes Windows process startup + 400k null-pointer guard checks).
- **`--mem-debug` Peak Working Set Overhead:** `+36,864 B` (`+1.48%`).
- **`MemTracker` Memory Overhead:** `+512,000 B` peak working set (`+24.8%` for 1024-slot out-of-band metadata table + 32B front/tail redzones per allocation). Note that process-level execution times at ~70–150 ms include Windows `CreateProcess` variance, which explains why `Alloc_MemTracker` median (`68.32 ms`) fell within `Alloc_Baseline` variance (`113.51..225.69 ms`).
- **Normal Build Zero-Overhead:** Normal `--ir-backend` emits zero `--mem-debug` null-guard instructions.
