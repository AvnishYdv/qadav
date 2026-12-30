# QADAV BENCHMARK METHODOLOGY

1. **Identical Workloads & Checksums:** All cross-language benchmarks (`scalar_50m` -> `CHK=1712607573`, `matmul_64x64_x20` -> `CHK=2112159744`, `ai_mlp_64x120ep` -> `64/64` accuracy) verify exact output equality across Qadav, Rust, Go, and Python 3.
2. **Compiler Flags & Anti-Folding Controls:**
   - **Qadav:** `bin\qyn_cli.exe build ...` (`--ir-backend` default optimization).
   - **Rust:** `rustc -O` with `std::hint::black_box(...)` to prevent compile-time loop elimination (verified by `34.378 ms` scalar / `18.698 ms` matmul execution times).
   - **Go:** `go build` with `//go:noinline`.
   - **Python 3:** `Python 3.15.0` (CPython). PyTorch is absent (`No module named 'torch'`), so AI MLP uses matched pure Python.
3. **Timing Separation:** Compilation runs before the timing loop. Native workloads use `5` warm-up runs followed by `30` measured repetitions (median, min, max, sample standard deviation via `statistics.stdev`).
4. **Honest Interpretation:** Qadav outperforms Python by `118.9x` (scalar 50M) and `23.2x` (matmul 64x64) and matches Go on scalar 50M (`125.13 ms` vs `127.46 ms`), while Rust (`-O`) remains faster on scalar (`3.64x`) and pointer-heavy matmul (`2.20x`) due to LLVM register/loop unrolling and direct slice indexing vs Qadav's `pe_get_u64`/`pe_set_u64`.
