# M107 Evidence Index

**Date:** 2026-12-03

| Claim / Test | Command | Source / Script | Observed Result |
|---|---|---|---|
| `SELF_IR_RC=24` reproduction | `bin\qyn_native.exe compiler\qyn_native.ydv --ir-backend -I compiler -o tmp_self_ir.exe` | `compiler/qyn_native.ydv:8057,8768` | `SELF_IR_BACKEND_RC=24` |
| 3-Stage Bootstrap | `powershell -ExecutionPolicy Bypass -File scripts/bootstrap.ps1` | `scripts/bootstrap.ps1` | `Stage1==Stage2==Stage3` (`CE40DAE1...`, `1,055,232 B`) |
| `M107-D` AutoMem | `powershell -ExecutionPolicy Bypass -File scripts/test_m107_completion.ps1` (TEST 1) | `stdlib/automem.ydv` | `AUTOMEM live=0/0 traps(uaf=1,df=1,oob=1,oom=1) am_500_ms=15 raw_500_ms=0` (`exit=42`) |
| `M107-G` Full Q8 Ckpt | `powershell -ExecutionPolicy Bypass -File scripts/test_m107_completion.ps1` (TEST 2) | `stdlib/inference_engine.ydv` | `Q8_FULL_CKPT bytes=116 roundtrip_ok=4/4 \| Q8_CKPT_SEC trunc=-3 bad_magic=-2 tamper=-4` (`exit=42`) |
| `M107-H` Real Grad Accum | `powershell -ExecutionPolicy Bypass -File scripts/test_m107_completion.ps1` (TEST 3) | `stdlib/inference_engine.ydv` | `GRAD_ACCUM K=4 updates=301 acc_ok=4/4` (`exit=42`) |
| `M107-J` + `M107-F` | `powershell -ExecutionPolicy Bypass -File scripts/test_m107_completion.ps1` (TEST 4) | `stdlib/avx2_ai.ydv`, `stdlib/qnmf_v4.ydv` | `U4_5K ms=0 vs sc_ms=0 \| QNMF_D32 id=12/12 ood_noisy=12/12` (`exit=42`) |
| NIST FIPS-202 SHA3-256 | `powershell -ExecutionPolicy Bypass -File scripts/test_sha3_fips202.ps1` | `internal/qadav_native/sha3.ydv:19` | `ALL 7 NIST FIPS 202 SHA3-256 TEST VECTORS PASSED` |
| Full 26-Suite Regression | `test_m107`..`test_m88`, `test_p17`, 4 QNMF suites | `scripts/test_*.ps1` | `TOTAL=26/26 FAILED_SUITES=0` |
