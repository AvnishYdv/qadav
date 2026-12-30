# Qadav Verified Benchmarks & Evidence Summary

- **Raw Machine-Readable Data:** [qadav_benchmarks_raw.csv](file:///c:/Users/avnis/Downloads/Qadav/benchmarks/raw/qadav_benchmarks_raw.csv) | [qadav_benchmarks_raw.json](file:///c:/Users/avnis/Downloads/Qadav/benchmarks/raw/qadav_benchmarks_raw.json)
- **Host:** Windows 10 Pro x64, `Intel(R) Core(TM) i5-6200U CPU @ 2.30GHz` (AVX2), `Intel(R) HD Graphics 520` (Vulkan `1.3.215`), `nvidia-smi=False`

## Head-to-Head Measured Results (Identical Checksums)
| Workload | Qadav | Python 3 | Go `1.27.3` | Rust `1.99.0 -O` | Notes |
|---|---:|---:|---:|---:|---|
| Startup (`noop`, 30 reps) | **`7.466 ms`** | `51.863 ms` | `12.216 ms` | `11.031 ms` | Qadav fastest |
| Scalar 50M (`CHK=1712607573`) | `125.129 ms` | `14,878.819 ms` | `127.458 ms` | **`34.378 ms`** | Qadav `118.9x` > Python, matches Go |
| Matmul `64x64 x20` (`CHK=2112159744`) | `41.193 ms` | `954.238 ms` | `20.871 ms` | **`18.698 ms`** | Qadav `23.2x` > Python |
| AI MLP `2->16->4` (64 samples, 120 ep) | **`284.134 ms`** | `378.022 ms` | — | — | Qadav full proc vs Python in-proc |

## QNMF-v8 vs Native Transformer (`tests/qnmf_v8_eval.ydv`)
- `N=256`: `7.4 ms` vs `38.9 ms` (`5.2x`)
- `N=512`: `27.6 ms` vs `182.3 ms` (`6.6x`)
- **`N=1024`: `31.4 ms` vs `555.8 ms` (`17.6x`)**
- **`N=2048`: `57.8 ms` vs `2,400.7 ms` (`41.5x`)**
- Matched `2288 == 2288` params (5 seeds): `FAIR_5SEED_WINS=5/5`, `18,784 B` vs `28,544 B`.

## Security, Purity & Self-Hosting
- `EXT_CORE_FILES=0` (zero C/C++/Python/Rust/Go/shell in core)
- Static PE imports of compiled GUI/AI EXEs: `['KERNEL32.dll']`
- 3-stage bootstrap: `S1 == S2 == S3` (`1,940,992` bytes, `BOOT_RC=0`)
- Historical detailed reports archived under `docs/archive/audits/`.
