# M120 — Bootstrap & Compatibility Report

**Date:** 2026-12-04  
**Compiler:** `bin/qyn_native.exe`  
**SHA-256:** `BFADDBCA0094720D2463EC65471C839EECA341F807B085EDFBA043D448ACFA14`  
**Size:** `1,195,520` bytes (`[IR-BACKEND] fns=251`)

## 1. 3-Stage Self-Hosting Bootstrap (`scripts/bootstrap.ps1`)

- **Stage 0 Seed:** `bootstrap/stage0/qyn_stage0_seed.exe` (`99F36A5A1189822ECBFDA6F3320FC35CBB85886D1BE9C073D1FD43D67F00BE36`, `1,155,584 B`)
- **Stage 1:** `BFADDBCA0094720D2463EC65471C839EECA341F807B085EDFBA043D448ACFA14` (`1,195,520 B`, `7131.73 ms`)
- **Stage 2:** `BFADDBCA0094720D2463EC65471C839EECA341F807B085EDFBA043D448ACFA14` (`1,195,520 B`, `6954.99 ms`)
- **Stage 3:** `BFADDBCA0094720D2463EC65471C839EECA341F807B085EDFBA043D448ACFA14` (`1,195,520 B`, `6948.06 ms`)
- **Fixed-Point Check:** `Stage2==Stage3=True | Stage1==Stage2==Stage3=True`

## 2. Full Regression Suite Results (11 Suites, All Executed After Final Edit)

| Suite | Result | Exit Code |
|---|---|---:|
| `scripts/test_m120_adversarial.ps1` | `8 passed, 0 failed` | `0` |
| `scripts/test_m119_parity.ps1` | `11 passed, 0 failed` | `0` |
| `scripts/test_m118_generics_parity.ps1` | `5 passed, 0 failed` | `0` |
| `scripts/test_m116_phase0c.ps1` | `37 passed, 0 failed` | `0` |
| `scripts/test_m116_phase0d.ps1` | `7 passed, 0 failed` | `0` |
| `scripts/test_m116_phase0e.ps1` | `33 passed, 0 failed` | `0` |
| `scripts/test_m115_v1_release_audit.ps1` | `7 passed, 0 failed` | `0` |
| `scripts/test_m110_dll_gc_ckpt_avx2.ps1` | `5 passed, 0 failed` | `0` |
| `scripts/test_m103_ecosystem.ps1` | `6 passed, 0 failed` | `0` |
| `scripts/test_memory_lifetime_safety.ps1` | `1 native binary + 7 negative checks PASSED` | `0` |
| `scripts/test_arena_safety.ps1` | `PASS` | `0` |
| **Total** | **`ALL_SUITES_FAILED=0`** (`11/11` suites) | **`0`** |
