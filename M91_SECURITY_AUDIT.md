# QADAV (.ydv) — M91 SECURITY AUDIT

- **Compiler Fuzzing (`verify_full_ecosystem.ps1`):** `100 / 100` adversarial inputs cleanly trapped with zero OS access violations (`0xC0000005`).
- **Borrow, Ownership & Stack Safety:**
  - Direct & nested cross-function alias conflict trapped (`code=19`).
  - `move const` rejected (`code=17`).
  - Use-after-move & double-move trapped (`code=16`).
  - Stack-frame cap (`slot > 240`) properly propagates `code=18` (`stack_cap_neg_rc=18`).
- **Patent Tamper & Integrity Verification:**
  - `#14 CB-SRCPP`: unauthorized key, wrong vault, revoked token, and expired token (`expiry <= 0`) all rejected (`-1`, `4/4 PASS`). *Limitation:* uses 63-bit FNV-1a in-process commitment rather than SHA3-256.
  - `#17 AGKE`: `examples/agke_tamper.ydv` fail-stops with `ExitProcess(0xDEADBEEF)` (`-559038737`) on digest tamper (`7/7 PASS`).
  - `#25 PCC`: `corrupt_pcc` on fields 1, 2, or 3 all fail verification (`0`, `8/8 PASS` + `pcc_v2=0, pcc_v3=0`).
