# M94 Bootstrap Reproducibility Report

**Procedure:** Clean-directory 4-stage self-hosting bootstrap (`tmp_m94_boot/`), deleted after verification.

## 1. Source File SHA256 Hashes
| File | SHA256 |
|---|---|
| `compiler/qyn_native.ydv` | `2C97CD5AAB89EBC261002F0A3BFBCCE22A8CC19F77345B1C3A15C338A1CBD504` |
| `compiler/qyn_ir.ydv` | `C4D4D4C36D4AC6C8CE9A5BD1BEAAB767016A187A2720F5578D32873D579CBBAE` |
| `compiler/qyn_regalloc.ydv` | `B7A5366EAEBFF094CCC0137FD7EEC7602B2E907A4DD53C1AB1F856293532BAD9` |
| `compiler/qyn_incremental.ydv` | `B04BD9DB9EE5FDFD9EC517EDEADBC06502C0D14E8E0BC9AD22F2575364BCBDE7` |
| `compiler/qyn_linker.ydv` | `4807517459616C50B1D783E295A8D9BCC8F03A50194DE343B8B617CCA6A291B8` |

## 2. Binary Stage SHA256 Hashes
| Stage | Command | Exit | Size (Bytes) | SHA256 |
|---|---|---:|---:|---|
| `Stage0` (`bin/qyn_native.exe`) | Seed binary | — | `530,944` | `2AE5E735EBC5D424B8B8BC7020B71EDD760EA94401519451F3CA70722589F7EC` |
| `Stage1` (`tmp_m94_boot/stage1.exe`) | `Stage0 compiler/qyn_native.ydv -o stage1.exe` | `0` | `530,944` | `2AE5E735EBC5D424B8B8BC7020B71EDD760EA94401519451F3CA70722589F7EC` |
| `Stage2` (`tmp_m94_boot/stage2.exe`) | `Stage1 compiler/qyn_native.ydv -o stage2.exe` | `0` | `530,944` | `2AE5E735EBC5D424B8B8BC7020B71EDD760EA94401519451F3CA70722589F7EC` |
| `Stage3` (`tmp_m94_boot/stage3.exe`) | `Stage2 compiler/qyn_native.ydv -o stage3.exe` | `0` | `530,944` | `2AE5E735EBC5D424B8B8BC7020B71EDD760EA94401519451F3CA70722589F7EC` |

**Result:** `MATCH_0123=True`, `MATCH_123=True` (Bit-for-bit reproducible fixed point).

## 3. Compiler Performance & Peak RAM (5-Run Measurements)
- **Self-Compile (`compiler/qyn_native.ydv`):** Median `432.83 ms`, P95 `489.98 ms`; Peak RAM Median `4.9 MB`, P95 `5.33 MB`
- **`1,000`-Function Module:** Median `193.43 ms`, P95 `248.15 ms`; Peak RAM Median `5.06 MB`, P95 `5.16 MB`; EXE Size `530,944` bytes
- **Incremental Build (`1,000`-fn module):** Cold Median `358.03 ms` (P95 `366.44 ms`) vs Cache Hit Median `49.72 ms` (P95 `100.5 ms`)
