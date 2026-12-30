# Qadav Package & Security Audit (`tools/qpk_*.ydv`, `stdlib/ed25519.ydv`, Compiler/Runtime Safety)

**Package Manager Binary:** `bin/qpk.exe` (`413,696 B`, ASLR `DLLCHAR=0x8160`)

## 1. QPK Package Manager & Supply-Chain Hardening (Stage 5 `0854e5c` + Stage 7)

| Security Mechanism | Implementation & Hardening Details | Verification |
|---|---|---|
| **Case-Insensitive Keyring & Rotation Block** | `tools/qpk_trust.ydv`: `_qt_cstr_eq_ci` & lowercase key normalization block uppercase-hex bypass of `REVOKED`/`ROTATED` keys; `qt_keyring_trust` blocks re-activating `ROTATED` keys; fail-closed keyring cap (`256 KB`); secret buffer `_qt_zeroize` before `VirtualFree` | `test_area_f_qpk_security.ydv` (`AREA_F_QPK_SECURITY_PASS`) |
| **Domain + Length-Framed SHA3-256 (`QPK2`)** | Both `_qpk_sha3_two_files` (`tools/qpk_cli.ydv`) and `_qr_sha3_pair_mem` (`tools/qpk_remote.ydv`) compute `SHA3-256("QPK2" \|\| le64(len1) \|\| buf1 \|\| le64(len2) \|\| buf2)` via hardware `keccak_f1600_hw` (`op=42`), preventing boundary-shift collisions (`("AB","C") != ("A","BC")`) | `test_area_f_qpk_security.ydv`, `test_qpk_security_mission5.ydv` |
| **Downgrade, Non-Clobber Init & Missing-Index Checks** | `_qpk_write_lock_v2` records `require_signed=1` when installed with `--require-signed`; `_qpk_cmd_verify` enforces `require_signed=1` even if omitted on CLI and validates direct manifest `dep.*` SemVer constraints without `index.db`; `qpk init` preserves existing `qadav.pkg`/`src/main.ydv` | `test_area_f_qpk_security.ydv`, `test_area_bg_build_cli.ydv`, `test_qpk_security_mission5.ydv` |
| **Reparse-Point Safe Cleanup** | `_qpk_rm_tree_prefix` inspects 16-bit DWORD `dwFileAttributes` (`0x400 = 1024`) and rejects directory junctions/reparse points (`yield -4`) instead of recursing outside prefix; paired `FreeLibrary(hk)` | `qpk_cli.ydv` + `ADV_03..10` |
| **Remote Publish & Schannel TLS Hardening** | `_qr_handle_publish_post` enforces Ed25519 signature + rejects locally `REVOKED`/`ROTATED` keys (`403`); `_qr_tls_client_handshake` (`SCH_CRED_AUTO_CRED_VALIDATION`) & `_qr_tls_recv_http` free `DeleteSecurityContext`, drain `SEC_I_CONTEXT_EXPIRED`, fail closed `-26` on `SEC_I_RENEGOTIATE` | `test_area_f_qpk_security.ydv` (live Schannel untrusted/wrong-CN TLS cert rejection), `test_qpk_security_mission5.ydv` (`T09`, `T10` `401`), `CI-10` TLS loopback |

## 2. Compiler, Cryptographic & Memory-Safety Hardening Summary
- **RFC 8032 Ed25519 (`stdlib/ed25519.ydv`) & WOTS (`internal/qadav_native/wots.ydv`):** Real Windows `BCryptGenRandom` OS CSPRNG, secret zeroization, `[8]A` torsion/identity point rejection, paired `FreeLibrary`.
- **Zero-Loophole Security & Trap Gates (`tests/qadav_zero_loophole_audit.ydv`):** `57/57` active gates (`AUDIT_EDGE_PASSED:22`, `AUDIT_NEG_COMPILE_PASSED:18`, `AUDIT_TRAPS_PASSED:18`) + `20/20` `code=10` stress + `10K` leak/tamper audit (`EXIT=0`).
- **Scope Note:** Local HTTPS tests verify Win32 Schannel TLS loopback roundtrip (`CI-10`), live Schannel untrusted self-signed / wrong-CN cert rejection (`test_area_f_qpk_security.ydv`), and plain-HTTP/TCP abort (`T09`); external public HTTPS endpoints are not contacted in offline CI.
