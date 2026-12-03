# M108 Evidence Index

**Date:** 2026-12-03

| Workstream | Command | Source | Observed Output |
|---|---|---|---|
| 3-Stage Bootstrap | `powershell -ExecutionPolicy Bypass -File scripts/bootstrap.ps1` | `compiler/qyn_native.ydv` | `Stage1==Stage2==Stage3` (`24C608BC...`, `1,055,232 B`) |
| `M108-F` AVX2 Unified IR | `scripts/test_m108_advancements.ps1` (TEST 1) | `stdlib/avx2_ai.ydv`, `compiler/qyn_regalloc.ydv` | `AVX2_IR has_avx2=1 avx_10k_ms=15 sc_10k_ms=32 \| VEX_VERIFIED(True,True,True)` |
| `M108-D` AutoMem Stress | `scripts/test_m108_advancements.ps1` (TEST 2) | `stdlib/automem.ydv` | `AUTOMEM_STRESS cycles=5000 ms=63 cycle_reclaimed=2 live=0/0` |
| `M108-H + J` QNMF $D=64$ & `#7` | `scripts/test_m108_advancements.ps1` (TEST 3) | `stdlib/qnmf_lowcost.ydv` | `QNMF_D64_PERSIST bytes=65696 roundtrip=16/16 \| QNMF_D64_5SEED tot=80/80` |
| Full 27-Suite Regression | `test_m108`..`test_m88`, `test_p17`, 4 QNMF | `scripts/test_*.ps1` | `TOTAL=27/27 FAILED_SUITES=0` |
