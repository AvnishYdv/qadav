# M119 — 3-Stage Bootstrap & Full Regression Verification Report

**Date:** 2026-12-04  
**Compiler:** `bin/qyn_native.exe`  
**SHA-256:** `AECA1599BF0E6270C1583EB4B19E12A78DD92E1A8A7DEFCE4A60BEDC7D0816EF`  
**Size:** `1,190,912` bytes (`[IR-BACKEND] fns=250`)

## 1. 3-Stage Self-Hosting Bootstrap (`scripts/bootstrap.ps1`)

- **Stage 0 Seed:** `bootstrap/stage0/qyn_stage0_seed.exe` (`SHA256=99F36A5A1189822ECBFDA6F3320FC35CBB85886D1BE9C073D1FD43D67F00BE36`, `1,155,584` bytes)
- **Stage 1:** `SHA256=AECA1599BF0E6270C1583EB4B19E12A78DD92E1A8A7DEFCE4A60BEDC7D0816EF`, `1,190,912` bytes, `6986.26 ms`
- **Stage 2:** `SHA256=AECA1599BF0E6270C1583EB4B19E12A78DD92E1A8A7DEFCE4A60BEDC7D0816EF`, `1,190,912` bytes, `7157.26 ms`
- **Stage 3:** `SHA256=AECA1599BF0E6270C1583EB4B19E12A78DD92E1A8A7DEFCE4A60BEDC7D0816EF`, `1,190,912` bytes, `7485.98 ms`
- **Fixed-Point Check:** `Stage2==Stage3=True | Stage1==Stage2==Stage3=True`

## 2. Full Regression Suite Results (Executed After Final Edit)

| Suite | Passed | Failed | Exit Code |
|---|---:|---:|---:|
| `scripts/test_m119_parity.ps1` | 11 | 0 | 0 |
| `scripts/test_m118_generics_parity.ps1` | 5 | 0 | 0 |
| `scripts/test_m116_phase0c.ps1` | 37 | 0 | 0 |
| `scripts/test_m116_phase0d.ps1` | 7 | 0 | 0 |
| `scripts/test_m116_phase0e.ps1` | 33 | 0 | 0 |
| `scripts/test_m115_v1_release_audit.ps1` | 7 | 0 | 0 |
| `scripts/test_m110_dll_gc_ckpt_avx2.ps1` | 5 | 0 | 0 |
| `scripts/test_m103_ecosystem.ps1` | 6 | 0 | 0 |
| **Total** | **111** | **0** | **0** |
