# QADAV (.ydv) — M91 EVIDENCE INDEX

**Final Compiler (`bin/qyn_native.exe`):** `5C8D8BD365B1BC8275799D8D9CE43910BD7B3144C13277803E573119F6C2F0E0` (`530,944` bytes)

## Modified / Created Files in M91
- `compiler/qyn_native.ydv` — Added `⟨`/`⟩`/`⟬`/`⟭` lexer tokens, `tensor<T>[R,C]` type & `tensor[[...]]` literal, `ethical_boundary`, `reasoning_chain`, `@gpu gpu_matmul` + `stub_matmul`, dynamic `corrupt_pcc` field 1–3, `INV-AGKE-4` `ExitProcess(0xDEADBEEF)` fail-stop, and `ctx_get_u64(ctx, 64)` error propagation for `code=18`.
- `scripts/test_m90_agke.ps1` — Added unmodified `examples/agke_tamper.ydv` fail-stop verification (`7/7 PASS`).
- `scripts/test_m91_tensor_matmul.ps1` — Added native `tensor<float64>` matmul correctness, `corrupt_pcc` field 2/3, and `100k` 2x2 benchmark (`4/4 PASS`).
- `docs/PROGRESS_LEDGER.md` — Updated with M91 (`91.15%`).
- 11 M91 report deliverables in repo root (`M91_*.md`).

## Verified Suite Exit Codes (Post-Final-Edit)
- `scripts\test_m90_cb_srcpp.ps1`: `RC=0` (`4/4 PASS`)
- `scripts\test_m90_agke.ps1`: `RC=0` (`7/7 PASS`)
- `scripts\test_m90_pcc.ps1`: `RC=0` (`8/8 PASS`)
- `scripts\test_m90_modules.ps1`: `RC=0` (`10/10 PASS`)
- `scripts\test_m91_tensor_matmul.ps1`: `RC=0` (`4/4 PASS`)
- `scripts\test_m88_completion.ps1`: `RC=0`
- `scripts\test_p17_ecosystem.ps1`: `RC=0` (`stack_cap_neg_rc=18`)
- `scripts\test_p16_ecosystem.ps1`: `RC=0`
- `scripts\test_p15_ecosystem.ps1`: `RC=0`
- `scripts\test_p14_language_system.ps1`: `RC=0` (`4/4 PASS`)
- `scripts\test_p14_cluster_architecture.ps1`: `RC=0` (`32/32`)
- `scripts\test_p13_compiler_safety.ps1`: `RC=0` (`7/7 PASS`)
- `scripts\test_p12_type_and_crypto.ps1`: `RC=0` (`8/8 PASS`)
- `scripts\test_p11_hardening.ps1`: `RC=0` (`18/18 PASS`)
