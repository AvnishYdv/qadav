# Qadav Security & Trust Boundary Status

**Branch:** `ecosystem-hardening` (re-verified post-remediation)  
**Zero-Loophole Security Gate:** `.\bin\qadav_zero_loophole_audit.exe` -> **`57/57` active gates + `20/20` `code=10` stress**, `0` crashes, `0` leaks, `EXIT=0`  

## Verified Security Controls (Windows x64)
1. **Package Signing & Keyring (`tools/qpk_trust.ydv`, `stdlib/ed25519.ydv`):**
   - RFC 8032 Ed25519 signatures + SHA-512, Windows `BCryptGenRandom` CSPRNG keygen, `[8]A` torsion/identity checks, secret buffer zeroization before `VirtualFree`.
   - Case-insensitive hex matching (`_qt_cstr_eq_ci`), anti-resurrection blocking of `REVOKED`/`ROTATED` publisher keys (`test_area_f_qpk_security.ydv`), domain + length-framed `QPK2` SHA3-256 lockfile digests (`op=42` `keccak_f1600_hw`).
   - Reparse-point/junction refusal (`0x400` check in `_qpk_rm_tree_prefix`) and `require_signed=1` downgrade enforcement.
2. **Transport Security (`tools/qpk_remote.ydv`):**
   - Win32 Schannel TLS (`SCH_CRED_NO_DEFAULT_CREDS | SCH_CRED_AUTO_CRED_VALIDATION`, zero manual cert-bypass flags), verified live against untrusted & wrong-CN certificates in `test_area_f_qpk_security.ydv` and loopback roundtrip in `CI-10`. *(Public internet endpoints are outside offline CI scope.)*
3. **PE32+ Binary Hardening (`compiler/qyn_regalloc.ydv`, `compiler/qyn_linker.ydv`):**
   - All 8 rebuilt tools (`1,185,792 B` `qyn_native.exe`, `qadav_boot.exe`, `qadav_build.exe`, `qyn_cli.exe`, `qadav_lsp.exe`, `qadav_dbg.exe`, `qpk.exe`, `qadav_release.exe`) emit `DllCharacteristics=0x8160` (`HIGH_ENTROPY_VA | DYNAMIC_BASE | NX_COMPAT | TERMINAL_SERVER_AWARE`).
   - `.github/workflows/ci.yml` strictly enforces macOS `codesign --verify --verbose=4 bin/qadav_macos_hello` (removed `|| true` masking).
4. **Memory & Runtime Traps:**
   - Compile-time checks: `const` (`code=17`), `move` (`code=16`), alias borrow (`code=19`), `Send`/`Sync` (`code=25`), `QRegion` escape (`code=26`), exhaustive `match` (`code=21/22`), circular import (`code=11`).
   - Runtime traps: bounds checks (`ExitProcess(99)`), `--mem-debug` guard pages, `QSlab` double-free (`-2`) / corruption (`-4`).

## Honest Open Security Limitations
1. **`text`/`int64` Pointer Aliasing (`REM-01`):** `_ir_be_type_compat` (`compiler/qyn_native.ydv:7964`) allows assigning raw `int64` values to `text` (`text s = 123; s = 123; emit s;` compiles cleanly with `rc=0` and triggers access violation `0xC0000005` at runtime).
2. **`--check` vs `--ir-backend` Legacy Split (`REM-03`):** Files containing legacy-only tokens (`agke.ydv`, `pcc.ydv`) exit `0` under `--check` alone vs `24` under `--check --ir-backend`.
3. **Division/Shift Edge Semantics (`REM-04`):** `/ 0` and `INT64_MIN / -1` raise hardware Win64 SEH exceptions (`0xC0000094`/`0xC0000095`); shift counts mask mod 64.
