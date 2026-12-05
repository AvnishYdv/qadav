# M121-G — Security & Correctness Regression Evidence Report

**Date:** 2026-12-05  
**Compiler:** `bin/qyn_native.exe` (`SHA256=012384975A4ABE076480F6AB3E0F70257EC57C652ADBA2ECCE884EA10CF91743`, `1,199,616` bytes, `[IR-BACKEND] fns=252`)

## 1. M121 New Test Suites (4 Test Suites + 1 Benchmark Suite)

| Script | Individual Tests | Passed | Failed | Exit Code |
|---|---:|---:|---:|---:|
| `scripts/test_m121_pointer_safety.ps1` | 4 (`PS_01` covers 18 cases + `PS_02..04` `--mem-debug`) | 4 | 0 | 0 |
| `scripts/test_m121_provenance.ps1` | 2 (`PROV_01` normal, `PROV_02` `--mem-debug`) | 2 | 0 | 0 |
| `scripts/test_m121_concurrency.ps1` | 3 (`CONC_01..03`) | 3 | 0 | 0 |
| `scripts/test_m121_lifetime.ps1` | 2 (`LIFE_01..02`) | 2 | 0 | 0 |
| `scripts/bench_m121_overhead.ps1` | 4 configs x 5 runs | PASS | 0 | 0 |

## 2. Historical Regression Suites (11/11 Suites Passed, `HIST_SUITES_FAILED=0`)

| Suite | Passed | Failed | Exit Code |
|---|---:|---:|---:|
| `scripts/test_m120_adversarial.ps1` | 8 | 0 | 0 |
| `scripts/test_m119_parity.ps1` | 11 | 0 | 0 |
| `scripts/test_m118_generics_parity.ps1` | 5 | 0 | 0 |
| `scripts/test_m116_phase0c.ps1` | 37 | 0 | 0 |
| `scripts/test_m116_phase0d.ps1` | 7 | 0 | 0 |
| `scripts/test_m116_phase0e.ps1` | 33 | 0 | 0 |
| `scripts/test_m115_v1_release_audit.ps1` | 7 | 0 | 0 |
| `scripts/test_m110_dll_gc_ckpt_avx2.ps1` | 5 | 0 | 0 |
| `scripts/test_m103_ecosystem.ps1` | 6 | 0 | 0 |
| `scripts/test_memory_lifetime_safety.ps1` | 1 native binary + 7 checks | 0 | 0 |
| `scripts/test_arena_safety.ps1` | PASS | 0 | 0 |
| **Total Historical Suites** | **11/11 suites** (**127+ individual checks**) | **0** | **0** |
