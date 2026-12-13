# Qadav Native Toolchain & Safe Tool Orchestration Specification

Every component of the Qadav toolchain is implemented purely in Qadav (`.ydv`) inside `tools/` and `compiler/`, with **0** C, C++, Go, Rust, Python, or PowerShell source dependencies.

---

## 1. Pure-Qadav Developer Toolchain (`tools/`)

| Tool Source | Binary | Verified Capabilities |
|---|---|---|
| `compiler/qyn_native.ydv` | `bin/qyn_native.exe` | Unified IR (`--ir-backend`), multi-file `import`/`-I`, `--check`, `--dll` (`.edata`), `--link` COFF linker, `--debug` (`.qdbg v2`), `--mem-debug`, `--stdin`, PE32+ ASLR (`0x8160`) |
| `tools/qadav_boot.ydv` | `bin/qadav_boot.exe` | Stage0-independent `--self-host` & Windows CNG SHA-256-verified `--from-seed` 3-stage fixed-point bootstrap (`Stage1 == Stage2 == Stage3`), temp `.obj` cleanup |
| `tools/qadav_build.ydv` | `bin/qadav_build.exe` | Manifest (`qadav.toml` / `qadav.pkg`) fingerprinting, recursive local `import` invalidation, `.qpk\deps\` hashing, `--check-only`, `--build`, `--clean` |
| `tools/qyn_cli.ydv` | `bin/qyn_cli.exe` | `new`, `init`, `build`, `run`, `test`, `bench`, `check`, `clean`, `version`, `doctor`; forwards `-o`, `-I`, `--debug`, `--mem-debug`; cleans stale `.obj` artifacts |
| `tools/qadav_lsp.ydv` | `bin/qadav_lsp.exe` | JSON-RPC 2.0 stdio server (`textDocumentSync: 2` incremental + full `didChange`, UTF-16 positions, Unicode `⟦ ⟧` & `/* */` aware formatter/spans, `documentSymbol`, `workspace/symbol`, `hover`, `definition`, `references`, `rename`, `codeAction`, multi-diagnostic compiler checks, safe `>64KB` frame drain) |
| `tools/qadav_dbg.ydv` | `bin/qadav_dbg.exe` | Win32 `DEBUG_ONLY_THIS_PROCESS` hardware INT3 (`0xCC`) / TF (`0x100`) debugger reading `.qdbg v2` & dynamic PE `.text` bounds; commands `b`, `bl`/`list`, `del`/`d`, `clear`, `c`, `s`, `n` (frame-RBP recursive safe), `finish`, `bt`, `locals`, `p`, `q` |
| `tools/qpk_cli.ydv` | `bin/qpk.exe` | Package manager with SemVer 2.0 (`stdlib/semver.ydv`), DAG cycle/conflict detection, RFC 8032 Ed25519 keyring (`key trust`/`rotate`/`revoke` with case-insensitive hex & rotated-key resurrection block), domain+length-framed `QPK2` SHA3-256 lockfile, `--require-signed` downgrade prevention, atomic staging/rollback/recover, and Schannel TLS (`Secur32.dll`) |
| `tools/qadav_release.ydv` | `bin/qadav_release.exe` | Standalone Windows x64 SDK packager staging `dist/qadav-windows-x64/` with FIPS-202 SHA3-256 `MANIFEST_SHA3.txt` |

---

## 2. Language-Level Safe Tool Orchestration (`tool_register` / `tool_call`) *(Design Pattern + Runtime `patents_ext` API)*

The Qadav design specifies native permission-bounded tool invocation contracts:

```qadav
tool_register file_scanner with tool_auth pre ⟦ 1 ⟧ post ⟦ 1 ⟧ ·
tool_call file_scanner⦅"app.log"⦆ audit audit_ledger ·
verify_chain audit_ledger ·
```

- **Pre/Post-Condition & Attestation Primitives:** In the current Unified IR runtime, bounded capability minting (`qesi_mint_cap`/`qesi_check_cap`), type-tagged proof witnesses (`ttpcr_mint_witness`/`ttpcr_verify_witness`), and QERA SHA3-256 step chaining (`stdlib/qnmf_agent.ydv` + `stdlib/patents_ext.ydv`) are compiled and executed natively via `op=42 keccak_f1600_hw`, failing closed on tamper (`0xDEADBEEF`).
- **Verification Gates:** Verified by `tests/test_qnmf_agent_e2e.ydv`, `tests/test_25_patents_full.ydv`, `tests/qadav_zero_loophole_audit.ydv`, `tests/test_area_de_lsp_dbg.ydv`, and `tests/test_area_f_qpk_security.ydv` using pure Qadav native executables (zero C/Go/Python/LLVM dependencies).
