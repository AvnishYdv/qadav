# Qadav Regression Evidence Index (`ecosystem-hardening`)

**Master Evidence Index — See also:**  
- [`QADAV_COMPLETE_FORENSIC_AUDIT_REPORT.md`](QADAV_COMPLETE_FORENSIC_AUDIT_REPORT.md)  
- [`QADAV_TEST_COVERAGE_MATRIX.md`](QADAV_TEST_COVERAGE_MATRIX.md)  
- [`QADAV_REMAINING_DEFECTS_AND_RISKS.md`](QADAV_REMAINING_DEFECTS_AND_RISKS.md)  
- [`QADAV_REMEDIATION_EVIDENCE_REPORT.md`](QADAV_REMEDIATION_EVIDENCE_REPORT.md)  

| Gate / Artifact | Command Executed Post-Edit | Exact Observed Result |
|---|---|---|
| 3-Stage Seed Bootstrap | `.\bin\qadav_boot.exe --from-seed` | `RC=0`, `BOOTSTRAP_SEED_SHA256_VERIFIED:1`, `Stage2==Stage3=1185792 B`, SHA3 `W0=2212381742745422080` |
| 3-Stage Self-Host | `.\bin\qadav_boot.exe --self-host` | `RC=0`, `Stage1==Stage2==Stage3=1185792 B`, `fns=279`, SHA3 `W0=2212381742745422080` |
| Clean-Clone Cold Seed | `git clone` -> empty `bin\` -> Stage0 -> `--from-seed` | `boot_cmp=0`, `from_seed=0`, `area_a_cmp=0`, `area_a_run=0` |
| Pure-Qadav CI Runner | `.\bin\qadav_ci_runner.exe` | `RC=0` (`CI-01..CI-11` pass; `INT50M=56.67ms`, `ARRSUM=1.03ms`, `QNMFV5=97.60ms`) |
| Stdlib 12-Gate Verify | `.\bin\qadav_stdlib_verify.exe` | `RC=0` (`ALL 12 STDLIB MODULES VERIFIED NATIVELY`) |
| Stdlib 48-File Check | `stdlib\*.ydv --check --ir-backend` | `total=48 fail=0` |
| Zero-Loophole Audit | `.\bin\qadav_zero_loophole_audit.exe` (rebuilt) | `RC=0` (`57/57 active gates + 20/20 code=10 stress`, `0` crashes, `0` leaks) |
| Post-Edit 19 Test Suites | `qadav_100_tests`, `test_div_pow2`, `test_semver`, `test_qv6_fd`, `qnmf_v8_eval`, `test_qnmf_agent_e2e`, `test_p9_breakthrough`, `test_25_patents_full`, `test_vulkan_spirv`, `qadav_tcp_tls_test`, `emit_cross_bins`, `test_area_{a,bg,c,de,f}`, `test_stdlib_audit_mission3`, `test_qpk_security_mission5`, `test_ecosystem_closure_mission6` | `total=19 fail=0` (`CMP=0 RUN=0` across all 19) |
| Standalone Real Apps | `examples\real_apps\app01..app13` (excl. `app04_math_mod` lib) | `total=13 fail=0` |
| SDK Packager & ASLR | `.\bin\qadav_release.exe` + PE inspection | `RC=0` (`MANIFEST_SHA3.txt` written); all 8 tools `DllChars=0x8160` |
| External Core Purity | `compiler/, stdlib/, tools/, internal/, bootstrap/, tests/, .github/` | `EXT_CORE_FILES=0` |
