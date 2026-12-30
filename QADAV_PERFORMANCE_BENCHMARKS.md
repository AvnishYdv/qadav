# QADAV PERFORMANCE BENCHMARKS

- **Host CPU:** `Intel(R) Core(TM) i5-6200U CPU @ 2.30GHz` (`AVX2_CAP=1`), Windows 10/11 x64

## 1. Qadav vs Rust vs Go vs Python 3 (50M LCG/XOR Loop, Identical `CHK=1712607573`, 5 Warmups + 30 Measured Reps)
- **Qadav (`--ir-backend`):** median **`123.81 ms`** (`min=121.87 ms`, `max=213.06 ms`, `stddev=25.26 ms`) — **1.04x faster than Go**, **115.2x faster than Python 3**
- **Rust (`rustc -O`, `black_box(50_000_000)`):** median **`34.53 ms`** (`min=33.19 ms`, `max=50.11 ms`, `stddev=4.39 ms`) — loop not constant-folded; Rust is ~3.59x faster than Qadav on this scalar loop
- **Go (`go build`, `//go:noinline`):** median **`128.59 ms`** (`min=126.42 ms`, `max=130.21 ms`, `stddev=1.01 ms`)
- **Python 3 (1 run):** **`14,265.53 ms`** (`14.27 s`)

## 2. Qadav O0 vs O2 AVX2 (30 Measured Reps + 5 Warmups, `tests/bench_m124_6_verify.ydv`, `CHK=16785408`)
- **`O0` (`--no-opt`):** compile `45.5 ms`, median `5296.31 ms` (`min=5232.30, max=9635.29, stddev=936.05`), `.text` `VMOVDQU=0, VPADDQ=0, VZEROUPPER=0`
- **`O2_AVX2` (`--ir-backend`):** compile `73.61 ms`, median `21.98 ms` (`min=20.91, max=28.45, stddev=1.71`), `.text` `VMOVDQU=1, VPADDQ=1, VZEROUPPER=1` — **240.96x** (workload-specific to `_bench_vec_add`)

## 3. AI Training, Inference & Web Throughput
- **NativeMLP `2->16->4`, 64 Samples, 120 Epochs (`lr=0.08`, `ACC=64/64`):**
  - **Qadav `proj_a_native_ai.exe` (full subprocess incl. Vulkan probe + checkpoint save/reload + parity check, 2 warmups + 10 reps):** median **`288.41 ms`** (`min=282.13 ms`, `max=329.33 ms`, `stddev=18.64 ms`), `CKPT_PARITY=1`
  - **Matched Pure-Python MLP (in-process training loop, 2 warmups + 10 reps):** median **`391.95 ms`** (`min=348.14 ms`, `max=710.61 ms`), **1.36x slower** than Qadav full subprocess
- **Transformer (`proj_b_transformer.exe`, `1688` params) vs QNMF-v8 (`proj_c_qnmf.exe`, `2288` params) on 16-sample sequence task:**
  - Transformer: `LOSS0_M=2486 -> LOSS1_M=1854`, `ACC=12/16`, `TRAIN_US=28693`
  - QNMF-v8: `LOSS0_M=2524 -> LOSS1_M=307`, `ACC=14/16`, `TRAIN_US=28137`
- **QNMF-v8 vs Transformer (`2288 == 2288` exact params, 5 seeds):** `FAIR_5SEED_WINS=5/5`; scaling `N=256..2048`: `4.8x` to `20.4x` faster, `18,784 B` vs `28,544 B` memory.
- **Web AI Deployment (`proj_f_ai_web_deploy.exe`):** 8 concurrent `Authorization: Bearer qadav_sec_300` requests (`F_CONC_8=8`) + 50 sequential `curl.exe` HTTP inference calls (`1138.4 ms`, `43.9 req/s` incl. process spawn).
