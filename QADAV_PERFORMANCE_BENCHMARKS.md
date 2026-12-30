# QADAV PERFORMANCE BENCHMARKS

- **Host CPU:** `Intel(R) Core(TM) i5-6200U CPU @ 2.30GHz` (`AVX2_CAP=1`)

## 1. Qadav vs Rust vs Go vs Python 3 (50M Loop, Identical `CHK=1638268701376`)
- **Qadav (`--ir-backend`):** median **`49.70 ms`** (raw: `49.83, 47.11, 49.7, 50.02, 46.34`) — **1.46x faster than Go**, **526.9x faster than Python 3**
- **Rust (`rustc -O`):** median **`31.68 ms`** (raw: `31.68, 30.64, 30.12, 34.54, 31.73`)
- **Go (`go build`):** median **`72.79 ms`** (raw: `100.71, 62.19, 71.19, 72.79, 95.99`)
- **Python 3:** **`26,185.26 ms`**

## 2. Qadav O0 vs O2 AVX2 (30 Measured Reps + 5 Warmups, `tests/bench_m124_6_verify.ydv`, `CHK=16785408`)
- **`O0` (`--no-opt`):** compile `45.5 ms`, median `5296.31 ms` (`min=5232.30, max=9635.29, stddev=936.05`), `.text` `VMOVDQU=0, VPADDQ=0, VZEROUPPER=0`
- **`O2_AVX2` (`--ir-backend`):** compile `73.61 ms`, median `21.98 ms` (`min=20.91, max=28.45, stddev=1.71`), `.text` `VMOVDQU=1, VPADDQ=1, VZEROUPPER=1` — **240.96x** (workload-specific to `_bench_vec_add`)

## 3. AI & Web Throughput
- **MLP 2->8->2 (250 epochs, `lr=0.25`):** Python loop `63.83 ms` vs Qadav full process (incl. GPU probe + checkpoint save/reload) `63.20 ms`.
- **QNMF-v8 vs Transformer (`2288 == 2288` exact params, 5 seeds):** `FAIR_5SEED_WINS=5/5`; scaling `N=256..2048`: `4.8x` to `20.4x` faster, `18,784 B` vs `28,544 B` memory.
- **Web AI Deployment (`proj_f_ai_web_deploy.exe`):** 50 sequential `curl.exe` HTTP inference calls in `1138.4 ms` (`43.9 req/s` incl. process spawn).
