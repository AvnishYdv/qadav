# QADAV (.ydv) — M91 BENCHMARK REPORT

## 1. Scalar Integer Kernel (`examples/p16_bench_kernel.ydv`, 10M FNV-1a + shift-mix)
- **Correctness Hash:** `8775622849733360730` (100% deterministic)
- **Binary Size:** `530,944` bytes
- **Measured (M90 10-run forensic audit):** Kernel `GetTickCount64` **min = 78 ms**, **median = 93 ms**, **max = 94 ms** (Wall median `95.88 ms`), vs pre-optimization `109 ms` and M88 baseline `140 ms`.

## 2. Native `tensor<float64>[2, 2]` + `stub_matmul` vs Scalar `array<float64>` Loop (`scripts/test_m91_tensor_matmul.ps1`)
- **Workload:** 100,000 iterations of `2x2` `float64` matrix multiplication (`[[1,2],[3,4]] * [[5,6],[7,8]] == [[19,22],[43,50]]`).
- **Warm-up:** 1 run; **Measured:** 5 runs.
- **Native `@gpu gpu_matmul` (`stub_matmul`):** `484, 500, 515, 516, 516 ms` (**median = 515 ms**).
- **Scalar `array<float64>` triple loop (pre-allocated `c`):** `16, 0, 15, 16, 0 ms` (**median = 15 ms**).
- **Honest Root Cause:** `stub_matmul` allocates a fresh output `Tensor2D` via `VirtualAlloc` on every iteration (100,000 OS syscalls), whereas the scalar loop writes in-place into pre-allocated `c`. Future optimization: arena/in-place `matmul_into` target.
