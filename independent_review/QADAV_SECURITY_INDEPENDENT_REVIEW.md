# Qadav — Independent Security Review (`HEAD 7f97d0d`)

**Scope Reviewed:** Compiler safety gates, runtime traps, memory allocators (`QSlab`, `QRegion`, `AutoHeap`), cryptography (`SHA3-256`, `Ed25519`, `WOTS`, OS CSPRNG), QPK trust/keyring/lockfile/registry/TLS, and QNMF attestation (`QERA`, `ECRA`).

---

## 1. Security Posture Matrix

| Domain | Mechanism Audited | Status | Key Evidence & Caveats |
|---|---|---|---|
| **Binary Protections (PE32+)** | `DYNAMIC_BASE`, `HIGH_ENTROPY_VA`, `NX_COMPAT`, `TERMINAL_SERVER_AWARE` | **VERIFIED (`0x8160`)** | Verified directly on `qyn_native.exe`, `qadav_boot.exe`, `qadav_build.exe`, `qyn_cli.exe`, `qadav_lsp.exe`, `qadav_dbg.exe`, `qpk.exe`, and `qyn_stage0_seed.exe`. |
| **Compiler Compile-Time Safety** | `const` (`17`), `move` (`16`), borrow (`19`), `Send`/`Sync` (`25`), `QRegion` escape (`26`), type narrowing (`10`), `break`/`continue` (`2`), unknown stmt (`2`) | **VERIFIED (`PASS`)** | Verified live via `qadav_zero_loophole_audit.ydv` (`57/57 + 20/20 code=10`), `test_area_a_compiler_hardening.ydv`, and `qadav_ci_runner.exe`. Compiler DoS bug (`F-01` float `>18` zeros hang) remains open. |
| **Runtime Memory Safety** | Array bounds traps (`rc=99`), `QSlab` double-free (`-2`), `SafeBuffer` traps, `concurrency` channel `EBUSY` (`-2`), `--mem-debug` guard pages | **VERIFIED (`PASS`)** | Verified live across `ZLA`, `AREA_C`, `PAT25` (#9 `QSlab`), and `M3_AUDIT`. |
| **Seed Bootstrap Integrity** | `tools/qadav_boot.ydv` BCrypt `SHA256` verification of `qyn_stage0_seed.exe` against `SEED_SHA256.txt` | **VERIFIED (`PASS`)** | Positive `0D587C22...` verified; flipped 1 nibble in isolated copy exited fail-closed (`RC=14`, `FAIL_SEED_SHA256_MISMATCH`). |
| **Cryptography (`SHA3-256`, `Ed25519`, `WOTS`, CSPRNG)** | NIST FIPS-202 `SHA3-256` (`op=42` `keccak_f1600_hw`), RFC 8032 `Ed25519` (`BCryptGenRandom` + `[8]A` torsion check + secret zeroization), CSPRNG-seeded `wots` | **VERIFIED (`PASS`)** | `AREA_C`, `AREA_F`, `PAT25` P5 (`sha3_test_entry`), `M5_QPK` all passed cleanly. (Note: `Sha3Digest` compares all 256 bits via `w0..w3`; some patent wrappers e.g. `qemwv` compress to single 64-bit word `w0` for i64 API convenience.) |
| **QPK Package Trust & Downgrade Prevention** | Case-insensitive keyring hex lookup/revoke (`qt_keyring_*`), `ROTATED` resurrection block, `"QPK2"` domain+length-framed SHA3-256, `require_signed=1` downgrade enforcement, path traversal / reparse (`0x400`) rejection | **VERIFIED (`PASS`)** | Both `test_area_f_qpk_security.ydv`, `test_qpk_security_mission5.ydv`, and `test_ecosystem_closure_mission6.ydv` passed `RC=0` fresh from source. Note `qpk init` silently overwrites existing `qadav.pkg` (`F-02`). |
| **HTTPS / Schannel TLS (`tools/qpk_remote.ydv`)** | `AcquireCredentialsHandleA` (`SCH_CRED_AUTO_CRED_VALIDATION=32`), `InitializeSecurityContextA` target host, `SEC_I_RENEGOTIATE` abort, trailing `SEC_I_CONTEXT_EXPIRED` plaintext extraction | **PARTIAL / CAVEAT (`F-04`)** | Source flags follow Win32 Schannel CA+hostname validation without manual override flags. **However**, runtime verification (`T09`) only hit a plain-HTTP TCP socket (`https://127.0.0.1:18946`), leaving positive TLS, wrong-hostname, untrusted-CA, and expired-cert tests **unexecuted**. |
| **QNMF Attestation & Abstention** | `QERA` rolling SHA3-256 (`0xDEADBEEF` tamper fail-stop `-4`), `ECRA` OOD abstention | **VERIFIED (`PASS`)** | `test_qnmf_agent_e2e.ydv` & `qnmf_v8_eval.ydv` verify 1-bit tamper fail-stop (`0xDEADBEEF`). |

---

## 2. Security Risk Assessment Summary

1. **No Secret / Key Material Leaks Observed in `qpk_trust.ydv` Diff:** `_qt_zeroize` is properly invoked on `sk64`, `sk_hex`, and `kbuf` across both error and success branches in `qt_keygen_publisher` and `qt_sign_package`.
2. **Primary Security Verification Gap (`F-04`):** Live TLS certificate-validation failure modes (wrong hostname, expired cert, self-signed untrusted cert) and live HTTPS package download remain unverified at runtime.
3. **Availability / Compiler DoS Risk (`F-01`):** Compiling untrusted `.ydv` source containing `0.00000000000000000001` causes unbounded CPU spin inside `qyn_parse_float_bits`.
