# M92 Benchmark and Memory Report

**Target Hardware:** Windows 10/11 x64, 8 GB RAM, CPU-only (`i5-6200U`, 2C/4T).

## Measured Benchmarks
1. **Monomorphized Generic vs Concrete Call (`2,000,000` iterations):**
   - `id_i64(i)` concrete loop: `0 ms` (`s1 = 1999999000000`)
   - `id_gen<int64>(j)` monomorphized loop: `15 ms` (`s2 = 1999999000000`)
   - Both compile to direct `call rel32` x86-64 instructions with zero runtime type-erasure boxing.
2. **Compiler Capacity & Memory:**
   - Compiler `ctx` allocation: `16 MB` (`16,777,216` bytes) per compile invocation, released on exit.
   - Token table capacity: `524,287` tokens (up from `56,428` effective collision ceiling).
   - Output PE binary: `530,944` bytes (`bin/qyn_native.exe`).
3. **Stress Test (`M92-3`):**
   - `500`-element `Vec<int64>` push + `for-in` + `200`-entry `Map<int64, int64>` multi-rehash + tombstone remove: `compile=0`, `run=0`.
