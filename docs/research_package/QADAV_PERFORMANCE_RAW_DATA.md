# QADAV PERFORMANCE RAW DATA

- **Machine-Readable Files:**
  - [qadav_benchmarks_raw.csv](file:///c:/Users/avnis/Downloads/Qadav/benchmarks/raw/qadav_benchmarks_raw.csv)
  - [qadav_benchmarks_raw.json](file:///c:/Users/avnis/Downloads/Qadav/benchmarks/raw/qadav_benchmarks_raw.json)
- **Host:** Windows 10/11 x64, `Intel(R) Core(TM) i5-6200U CPU @ 2.30GHz` (AVX2), `rustc 1.99.0`, `go 1.27.3`, `Python 3.15.0` (PyTorch absent).

## Measured Results Summary
| Category | Language / Mode | Warmups | Reps | Median (`ms`) | Min (`ms`) | Max (`ms`) | Stddev (`ms`) | Checksum / Output |
|---|---|---|---|---|---|---|---|---|
| `startup_noop` | `qadav` | 5 | 30 | `7.466` | `6.390` | `11.039` | `0.864` | exit 0 |
| `startup_noop` | `rust_O` | 5 | 30 | `11.031` | `9.751` | `13.404` | `0.872` | exit 0 |
| `startup_noop` | `go` | 5 | 30 | `12.216` | `10.860` | `13.663` | `0.826` | exit 0 |
| `startup_noop` | `python3` | 5 | 30 | `51.863` | `45.127` | `93.809` | `10.637` | exit 0 |
| `scalar_50m` | `qadav_ir` | 5 | 30 | `125.129` | `122.066` | `244.208` | `29.590` | `CHK=1712607573` |
| `scalar_50m` | `rust_O` | 5 | 30 | `34.378` | `32.941` | `106.373` | `18.163` | `CHK=1712607573` |
| `scalar_50m` | `go` | 5 | 30 | `127.458` | `123.993` | `131.713` | `1.832` | `CHK=1712607573` |
| `scalar_50m` | `python3` | 0 | 1 | `14878.819` | `14878.819` | `14878.819` | `0.000` | `CHK=1712607573` |
| `matmul_64x64_x20` | `qadav_ir` | 5 | 30 | `41.193` | `39.141` | `48.426` | `1.902` | `CHK=2112159744` |
| `matmul_64x64_x20` | `rust_O` | 5 | 30 | `18.698` | `16.400` | `21.873` | `1.664` | `CHK=2112159744` |
| `matmul_64x64_x20` | `go` | 5 | 30 | `20.871` | `19.775` | `28.550` | `2.426` | `CHK=2112159744` |
| `matmul_64x64_x20` | `python3` | 1 | 3 | `954.238` | `953.839` | `988.451` | `19.869` | `CHK=2112159744` |
| `ai_mlp_64x120ep` | `qadav_native_full_proc` | 2 | 10 | `284.134` | `271.585` | `317.868` | `15.256` | `ACC=64/64` |
| `ai_mlp_64x120ep` | `python3_in_proc` | 2 | 10 | `378.022` | `324.860` | `475.783` | — | `acc=64/64` |
| `db_acid_4t_recovery` | `qadav_db_native` | 2 | 10 | `19.308` | `17.405` | `25.689` | `2.473` | `active=3`, `4threads` |
