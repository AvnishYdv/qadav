# M94 Regression Results

All regression suites were executed after the final compiler and IR edits:

| Suite | Exit Code | Summary |
|---|---:|---|
| `scripts/test_m94_native_backend.ps1` | `0` | `passed=6 failed=0` (IR verify/opt, physical GPR + spill + differential PE + bad_rc=-1, PE32+ header, multi-obj COFF link `exit=42` + errors `-1..-3`, `--incremental`/`--budget`, `code=19`) |
| `scripts/test_m92_language.ps1` | `0` | `PASS=15 FAIL=0` (generics, bounds, match exhaustiveness, 500-Vec/200-Map stress, 7/7 apps, selfhost check) |
| `scripts/test_m91_tensor_matmul.ps1` | `0` | `4 PASSED, 0 FAILED` (tensor matmul + PCC fields 2/3 + bench) |
| `scripts/test_m88_completion.ps1` | `0` | `ALL M88 COMPLETION TESTS PASSED` (alias `code=19`, Win64 float64 DLL ABI `11.25`, Schannel TLS 1.2, QECMT/EEA/BARAT/QECMA/PCC) |
| `scripts/test_p17_ecosystem.ps1` | `0` | `ALL P17 ECOSYSTEM TESTS PASSED` (5-seed QNMF `S4c=142/160`, `forgetA=1/80`, stack cap `code=18`) |
| `scripts/test_m90_agke.ps1` | `0` | `7 PASSED, 0 FAILED` |
| `scripts/test_m90_cb_srcpp.ps1` | `0` | `4 PASSED, 0 FAILED` |
| `scripts/test_m90_modules.ps1` | `0` | `10 PASSED, 0 FAILED` |
| `scripts/test_m90_pcc.ps1` | `0` | `8 PASSED, 0 FAILED` |
| `scripts/verify_qnmf_finite_difference.ps1` | `0` | `rel_err = 3.90580127675336E-11 < 1E-05`, `64.49x` memory advantage at `N=2048` |
| `scripts/test_p13_qnmf_dynamic_slots.ps1` | `0` | 5 seeds (`42,123,999,2026,7777`) across `D=16,32,64` + `CONT_ABC` |
| `scripts/test_p14_qnmf_advanced.ps1` | `0` | 5 seeds `D64_SPLIT 64/64` + `1Hop=8/8, 2Hop=8/8` |
| `scripts/benchmark_qnmf_fair_controlled.ps1` | `0` | Parameter-normalized `98,304` FP32 params, 5 seeds, `65.6x` memory reduction at `N=2048` |
