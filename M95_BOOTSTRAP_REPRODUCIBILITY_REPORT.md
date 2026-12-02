# M95 Bootstrap Reproducibility Report

**Procedure:** Clean-directory 3-stage self-hosting bootstrap (`tmp_m95_boot/s1.exe`, `s2.exe`, `s3.exe`) from `compiler/qyn_native.ydv` (which imports `qyn_linker.ydv` -> `qyn_regalloc.ydv` -> `qyn_ir.ydv`).

## 1. Source & Binary SHA256 Hashes
| File | Size (Bytes) | SHA256 |
|---|---:|---|
| `compiler/qyn_native.ydv` | `404,947` | `5AE6921B1AB7B8E9B11823AAA64915D00C47373A28B3C13796A601A318886FD7` |
| `compiler/qyn_ir.ydv` | `16,942` | `31F797C08C60805C12AD95F90BD370F068E73EBA594B7ED883A949B566F4B4D4` |
| `compiler/qyn_regalloc.ydv` | `36,132` | `F802140E91632CAFB2A959C81358938446E4847FC348891F7F1E8A8940A81787` |
| `compiler/qyn_linker.ydv` | `18,025` | `B4BFC6B5662D6B3B3094312A3CD099BBFB6DD99B2E5294B7809CCE3C1DCDEDE2` |
| `compiler/qyn_incremental.ydv` | `3,217` | `B04BD9DB9EE5FDFD9EC517EDEADBC06502C0D14E8E0BC9AD22F2575364BCBDE7` |
| `bin/qyn_native.exe` (`Stage1==Stage2==Stage3`) | `530,944` | `A6EC42A7BC74170CBE0B01BBE1DF87560A09AFD24BCA6D55E358B047ECB3D718` |

## 2. Verification
- `Stage1 == Stage2 == Stage3`: `MATCH_123=True`
- `Stage3` copied to `bin/qyn_native.exe` and verified across all 14 M88–M95 & QNMF suites.
