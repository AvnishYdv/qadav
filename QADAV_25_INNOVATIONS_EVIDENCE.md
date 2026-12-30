# QADAV 25 INNOVATIONS EVIDENCE (`M124.13 PARTIAL`)

- **Test Command:** `.\bin\test_p25.exe` (`tests/test_25_patents_full.ydv`) → `PATENTS_25_FULL_PASS=25/25`, `P25_RC=0`.

## Honest Breakdown
1. **14 Dedicated Algorithms:**
   - `#1` Zero-Libc Tensor/NN (`stdlib/ai_ir.ydv`), `#2` PSKE (`pske_encode_factors`, `pske_verify_gcd`), `#3` QTEM (`qtem_minimize_ising`), `#4` CIR/QNMF-v8 (`stdlib/qnmf_v8.ydv`), `#5` FIPS-202 SHA3-256 (`internal/qadav_native/sha3.ydv`), `#6` QEEH (`qeeh_eval_hamiltonian`), `#7` QEMWV (`qemwv_seal_weights`, `qemwv_verify_weights`), `#8` MCTP (`mctp_merkle_root`, `mctp_verify_step`), `#9` QEMP/QSlab (`stdlib/memory.ydv`), `#10` QECMT (`qecmt_project_transfer`), `#12` QECMA (`qecma_attest_cross_modal`), `#17` AGKE (`internal/qadav_native/vulkan_gpu.ydv`), `#19` BARAT (`barat_median3`), `#21` EEA (`eea_clamp_envelope`).
2. **11 Shared-Primitive / Prototype Implementations (Kept `PARTIAL`):**
   - `#11` QERA, `#13` QEC-QEMP (TMR majority), `#14` CB-SRCPP, `#15` TTPCR, `#16` QESI, `#18` CDAGA, `#20` SEA, `#22` AAD (margin abstention), `#23` RSCA, `#24` CTSA, `#25` PCC.
   - All 11 pass positive and negative/tamper tests in `test_25_patents_full.ydv`, but 9 rely on shared `_pat_sha3_u64_pair`/`_pat_digest_f64` cryptographic helpers and legal patent grant status is outside repository scope.
