# Qadav Ecosystem Closure Audit (Missions 1–6)

**Branch:** `ecosystem-closure`  
**Base Commit Before Mission 6:** `c7bfd49e572587e479993c5bd4c570ad189b393e` (Mission 5)  
**Scope:** Independent end-to-end & adversarial closure across compiler, runtime, stdlib, QPK, build system, LSP, debugger, self-hosting, and security.

---

## 1. Missions 1–6 Consolidation Summary

1. **Mission 1 (`8fa0621` — LSP):** Completed multi-document JSON-RPC 2.0 `qadav_lsp.exe` with lexer-aware `rename`, `references`, `formatting`, `codeAction`, and malformed/invalid-state error handling.
2. **Mission 2 (`3f6c446` — Debugger):** Added `--debug` `.qdbg` v2 symbol emission in `compiler/qyn_native.ydv` and Win64 `DEBUG_ONLY_THIS_PROCESS` `INT3`/trap-flag debugger `qadav_dbg.exe` (`b`, `c`, `s`, `n`, `finish`, `bt`, `locals`, `p`, `q`).
3. **Mission 3 (`dbade56` — Stdlib):** Audited and hardened `47`/`48` stdlib modules (`stdlib/`) with bounds/null guards and memory cleanup (`tests/test_stdlib_audit_mission3.ydv`).
4. **Mission 4 (`55651e7` — Bootstrap):** Implemented `--self-host` (Stage0-independent) and `--from-seed` (recoverable cold-start) modes in `tools/qadav_boot.ydv`.
5. **Mission 5 (`c7bfd49` — Security & QPK):** Added RFC 8032 Ed25519 package signing (`stdlib/ed25519.ydv`), OS-CSPRNG keyring (`tools/qpk_trust.ydv`), remote HTTP+Schannel TLS registry (`tools/qpk_remote.ydv`), and atomic staging/rollback/recovery (`tests/test_qpk_security_mission5.ydv`).
6. **Mission 6 (Current Closure Audit):**
   - Identified and fixed an intermittent Windows process-exit hang (`Wait=EventPairLow`, `ec_t=1`, `ec_p=259`) caused by `main()` returning via bare `ret` (`RtlExitUserThread`) instead of `ExitProcess`. Added a 19-byte `_start` entry stub (`sub rsp, 40; call main; mov ecx, eax; call [ExitProcess]; ud2`) in `compiler/qyn_native.ydv`, rebuilt `bin/qyn_native.exe` and all tools, verified stub bytes in `bin/qpk.exe`, and confirmed **`0/40` hangs** (`STRESS_40_BAD_RC=0`).
   - Expanded `_qpk_resolve_one` dependency depth cap from `16` (`4096 B`) to `64` (`16384 B`) in `tools/qpk_cli.ydv` so 20-package transitive DAGs resolve without error (`ADV_08`).
   - Updated `tools/qadav_boot.ydv` `--from-seed` mode to require `Stage2 == Stage3` fixed-point convergence when bootstrapping from a historical `Stage0` binary, while preserving strict `Stage1 == Stage2 == Stage3` for `--self-host`.
   - Added independent pure-`.ydv` end-to-end and adversarial suite `tests/test_ecosystem_closure_mission6.ydv` (`M6_RUN_EC=0`).

---

## 2. End-to-End Verification Matrix (`tests/test_ecosystem_closure_mission6.ydv`)

| Test ID | Scenario Exercised | Fresh Post-Fix Outcome |
|---|---|---|
| `E2E_01` | Fresh QPK registry init, OS-CSPRNG Ed25519 keygen, signed publish (`leaf_math@1.0.0`, `mid_vec@1.2.0`), transitive install, `qadav.lock` SHA3-256 + trust verify | `[PASS] E2E_01` (`qadav.lock sha3_256=0ca54c...7ce67b`) |
| `E2E_02` | `qadav_build.exe` cold miss -> cache hit -> direct `qadav.lock` invalidation miss -> transitive `.qpk/deps/*.ydv` edit invalidation miss -> cache hit | `[PASS] E2E_02` (`CACHE MISS`/`HIT` transitions exact) |
| `E2E_03` | Parse + `--check` + `--ir-backend` compile + `--dll` emission & runtime call + QPK transitive dep + stdlib JSON/SHA3 + `qyn_cli test` | `[PASS] E2E_03` (`APP_E2E_OK`, `qyn_cli test rc=0`) |
| `E2E_04` | Live `qadav_lsp.exe` JSON-RPC 2.0 session: `initialize`, `didOpen` (diagnostic), `codeAction`, `didChange`, `formatting`, `rename`, `references`, `shutdown`, `exit` | `[PASS] E2E_04` |
| `E2E_05` | Compile with `--debug` (`.qdbg` v2) and attach live `qadav_dbg.exe` (`b`, `c`, `locals`, `p s` -> `s = 15`, `bt`, `c` -> exit `22`) | `[PASS] E2E_05` |

---

## 3. Adversarial Verification Matrix (`ADV_01..ADV_11` + Bootstrap)

| Scenario | Description | Observed Result & Exit Code |
|---|---|---|
| `ADV_01` | Malformed syntax (`int64 x = ;`) | Rejected (`Compiler Syntax Error`, `PASS`) |
| `ADV_02` | Invalid implicit `float64 -> int64` narrowing & generic constraint violation (`NumBox<text>`) | Rejected by `--ir-backend` (`Compiler Error (code=10)`, `rc=10`); `--check` passes narrowing (documented below) |
| `ADV_03` | Missing dependency in `qadav_build` & `qpk install` | Rejected (`qadav_build` `rc=6`; `qpk` `rc=3`, `PASS`) |
| `ADV_04` | Corrupt `qadav.lock` hash | Rejected (`LOCK MISMATCH`, `PASS`) |
| `ADV_05` | 1-byte tampering in installed `.qpk/deps/*.ydv` | Rejected (`LOCK MISMATCH`, `PASS`) |
| `ADV_06` | Runtime array OOB & `--mem-debug` NULL deref trap | Trapped safely (`rc=99`, `PASS`) |
| `ADV_07` | `QSlab` double-free (`-2`), unaligned free (`-1`), & `QRegion` bounds/UAF guards | Verified (`PASS`) |
| `ADV_08` | 20-package deep transitive DAG (`pkg19..pkg00`) resolution, install, and lock verification | Resolved, installed & verified (`PASS`) |
| `ADV_09` | Repeated deterministic builds (`app1.exe` vs `app2.exe` SHA3/byte equality) | Identical output (`PASS`) |
| `ADV_10` | Interrupted install (`.qpk/tx_state=IN_PROGRESS`) trap & `qpk recover` | Trapped `rc=8`, recovered `rc=0` (`PASS`) |
| `ADV_11` | Cross-module `--dll` + QPK dep + stdlib integration | Verified (`APP_E2E_OK`, `PASS`) |
| Bootstrap | Cold `--from-seed` (`Stage2==Stage3`) + `--self-host` (`Stage1==Stage2==Stage3`) | `1165824 B` exact fixed point, `EC=0` (`PASS`) |

---

## 4. Honest Contradictions & Remaining Defects Observed

1. **`--check` vs `--ir-backend` Type-Checking Split:** `compiler/qyn_native.ydv` guards `qyn_ir_backend_compile_to_pe` with `when is_chk_m == 0`. Consequently, `bin\qyn_native.exe --check` skips IR-level implicit narrowing diagnostics (`int64 x = 1.5;` exits `0` under `--check` vs `rc=10` under `--ir-backend`). Furthermore, `text` aliases `i64` pointers in Unified IR to enable Win32 API calls without marshaling shims, so `int64 x = "bad";` is accepted by `--ir-backend`.
2. **Legacy Historical `qyn_stage0_seed.exe` Delta:** Because `compiler/qyn_native.ydv` gained the 19-byte `_start` `ExitProcess` stub in Mission 6, `bootstrap/stage0/qyn_stage0_seed.exe` (`1,150,976 B`) produces a Stage 1 binary without the `_start` stub, while Stage 1 produces Stage 2 (`1,165,824 B`) and Stage 2 produces an identical Stage 3 (`1,165,824 B`).
3. **Non-Windows Execution Coverage:** Local execution hardware is Windows x64 (`Win32 PE32+`). ELF64 and Mach-O 64 generation was verified locally (`bin/emit_cross_bins.exe` `CROSS_RUN_EC=0`), whereas OS kernel loading/execution on Linux and macOS relies on `.github/workflows/ci.yml` runners (`ubuntu-latest`, `macos-15-intel`) and was not executed locally on this host.
4. **`app04_math_mod.ydv` in `examples/real_apps/`:** This file is a helper library module (`poly_eval`, `sum_range`) imported by `app04_imports_modules.ydv`, so compiling it directly as an entrypoint yields `EC=13` (`main` missing), whereas all `13/13` standalone apps `app01..app13` compile and exit `0`.
