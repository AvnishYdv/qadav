# M121-F — Performance & Memory Overhead Report

**Date:** 2026-12-05  
**Script:** [bench_m121_overhead.ps1](file:///c:/Users/avnis/Downloads/Qadav/scripts/bench_m121_overhead.ps1) (`5` runs per configuration, Windows x64)

| Configuration | Binary Size | Median Time | Min..Max Spread | Peak Working Set |
|---|---:|---:|---:|---:|
| `A_Normal (--ir-backend)` (200k byte R/W) | `3,584 B` | `83.81 ms` | `82.11..419.86 ms` | `2,805,760 B` |
| `B_MemDebug (--mem-debug)` (200k guarded R/W) | `4,608 B` | `82.31 ms` | `54.35..427.29 ms` | `2,498,560 B` |
| `C_ProvPtr_Checked` (50k `ProvPtr` offset+R/W) | `45,568 B` | `553.83 ms` | `505.89..839.10 ms` | `207,597,568 B` |
| `D_ProvPtr_Plus_MemDebug` (50k + `--mem-debug`) | `53,248 B` | `889.43 ms` | `721.58..1,216.40 ms` | `207,601,664 B` |

## Analysis

- **`--mem-debug` vs Normal:** Adds `+1,024 B` (`+28.6%` on minimal 3.5 KB binary) for inline `ptr < 1`, `off < 0`, and `ptr + off < ptr` guards; execution median (`82.31 ms` vs `83.81 ms`) is within Windows `CreateProcess` startup variance.
- **`ProvPtr` Checked Loop Overhead:** `mem_ptr_offset` returns a newly `VirtualAlloc`-backed `ProvPtr` record (4 KB minimum OS page commit per call -> `~207.6 MB` peak WS over 50k iterations, `553.83 ms` median). This confirms why `ProvPtr` should be used for boundary/API provenance rather than inner-loop per-byte cursor stepping.
