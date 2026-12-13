# Qadav Security & Safety Status

**Branch:** `ecosystem-closure`  
**Audit Basis:** Post-Mission 6 rebuild verified via `qadav_ci_runner.exe`, `qadav_zero_loophole_audit.ydv`, `test_qpk_security_mission5.ydv`, `test_ecosystem_closure_mission6.ydv`, and `test_qnmf_agent_e2e.ydv`.

---

## 1. Compiler, Linker & Runtime Security Controls

| Control | Implementation | Verified Behavior |
|---|---|---|
| **Process Exit Termination Stub (Mission 6 Fix)** | `compiler/qyn_native.ydv` `_start` 19-byte stub | Calls `main()`, passes return code to Windows `ExitProcess(eax)` (`ud2` guard after call). Eliminated intermittent 30–60s background OS threadpool hangs (`0/40` hangs in stress test). |
| **ASLR & DEP/NX PE32+ Hardening** | `compiler/qyn_native.ydv` + `compiler/qyn_linker.ydv` | PE32+ `.exe` and `--dll` emit `.reloc` base relocations with `IMAGE_DLLCHARACTERISTICS_DYNAMIC_BASE` + `NX_COMPAT` (`0x8160` verified in `ZLA`). |
| **Checked Array Bounds & `--mem-debug`** | Unified IR bounds guards + runtime checks | Out-of-bounds array indexing (`a[99]`), NULL `pe_get_byte`, negative offset `-1`, and signed overflow offset trap deterministically with `ExitProcess(99)` (`CI-04`, `ADV_06`, `ZLA 18/18` runtime traps). |
| **Heap / Arena / Slab Safety (`stdlib/memory.ydv`)** | `QSlab` & `QRegion` & `AutoMem` | `QSlab` rejects double-free (`-2`), unaligned/OOB free (`-1`), and canary tampering (`-4`). `QRegion` enforces allocation bounds, UAF/double-free guards, and compile-time local region escape rejection (`code=26`, `ADV_07`). |
| **Compile-Time Ownership, Mutability & Concurrency** | Unified IR semantic checks | Enforces `const` (`code=17`), move (`code=16`), mutable alias borrow (`code=19`), exhaustive `match` (`code=21/22`), and `Send`/`Sync` capture guard on `CreateThread` (`code=25`, `CI-03`, `CI-10`, `ZLA 18/18`). |
| **Cognitive & AI Trace Attestation** | `stdlib/qnmf_agent.ydv` + `sha3.ydv` | Hardware `op=42` `SHA3-256` trace attestation (`QERA`) and `ECRA` OOD abstention (`0%` hallucination), failing closed with `0xDEADBEEF` (`-4`) on 1-bit checkpoint or trace tampering (`test_qnmf_agent_e2e.ydv`, `EC=0`). |

---

## 2. Package Manager (`qpk`) & Supply-Chain Security

| Feature | Backing Primitives | Verified Tests (`test_qpk_security_mission5.ydv` & `M6`) |
|---|---|---|
| **Content Integrity** | NIST FIPS-202 `SHA3-256` (`op=42` `keccak_f1600_hw`, 7 KAT vectors) | 1-bit payload tampering (`T01`, `ADV_05`), modified manifest (`T04`), corrupt `qadav.lock` (`ADV_04`), and dependency metadata tampering (`T05`) rejected with nonzero exit codes. |
| **Package Signatures & Trust Store** | Pure-`.ydv` RFC 8032 `Ed25519` (`stdlib/ed25519.ydv`) + `BCryptGenRandom` OS-CSPRNG (`tools/qpk_trust.ydv`) | RFC 8032 KAT passes; invalid signatures (`T02`), untrusted keys (`T03`), cross-package signature substitution (`T05`), unsigned packages with `--require-signed` (`T06`), and revoked publisher keys (`T07`) all fail closed; publisher key rotation verified (`T07`). |
| **Remote Registry & Transport Security** | Windows `Schannel` + `Crypt32` + `WS2_32` (`stdlib/http.ydv`, `tools/qpk_remote.ydv`) | Unauthorized remote publish rejected (`401`, `T10`); malformed HTTP responses, invalid TLS endpoints, and unreachable ports rejected (`T09`); offline mode preserved without network calls (`T12`). |
| **Transactional Rollback & Crash Recovery** | `.qpk/tx_state` journal (`IN_PROGRESS`) + previous snapshot staging | Interrupted installation blocks verification (`rc=8`) until `qpk recover` restores consistent state (`T08`, `ADV_10`); failed upgrade (`qpk rollback`) restores prior verified dependency versions cleanly (`T11`). |
| **Path Traversal Prevention** | Normalized path checks in `tools/qadav_build.ydv` & `tools/qpk_cli.ydv` | Rejects `..`, drive/UNC traversal, and unsafe cache delete paths (`qpk cache clean` deletes only `.qpk/cache`). |

---

## 3. Explicit Trust Assumptions & Known Security Limitations

1. **Implicit Pointer Interop in Default Release Mode:** Outside `--mem-debug`, raw FFI intrinsics (`pe_get_byte`, `pe_set_u64`, `VirtualAlloc`) execute directly on addresses supplied by Win32 FFI code (`stdlib/text` also aliases `i64` pointers). Callers writing kernel/FFI modules must still maintain valid pointer lifetimes or enable `--mem-debug` during testing.
2. **`--check` Flag Narrowing Skip:** As noted in the Completion Matrix and Audit, `bin/qyn_native.exe --check` skips IR-stage narrowing validation (`int64 x = 1.5;`); security-sensitive builds must invoke `--ir-backend` (default compiler pipeline), not `--check` alone.
3. **Private Key Storage Scope (`tools/qpk_trust.ydv`):** Local publisher signing keys are generated using OS `BCryptGenRandom` and stored on disk inside the active workspace `.qpk` trust/key directory under standard Windows user ACLs, rather than hardware TPM/HSM isolation or password-encrypted keystore wrapping.
4. **Windows Host Execution Scope:** Native execution, ASLR verification, Schannel TLS certificate validation, and hardware `INT3` traps were verified on Windows x64 PE32+ binaries. Cross-platform Linux ELF64 and macOS Mach-O 64 runtime behavior is governed by `.github/workflows/ci.yml` CI runners.
