# Independent Register of Remaining Defects, Gaps & Risks

All findings below were directly observed in source code, `git status`, binary PE/ELF/Mach-O inspection, or live command execution against `HEAD` `7f97d0d`.

---

## 1. High-Severity Defects (Merge Blockers)

### `F-01` — Compiler Infinite Hang on Float Literals with `>=19` Leading Fractional Zeros (`High`)
- **Files:** `compiler/qyn_native.ydv:6305-6355` (`qyn_parse_float_bits`), `compiler/qyn_native.ydv:1448` (`qyn_lex`)
- **Root Cause:** In `qyn_parse_float_bits`, significant digit counting checks `when num > 0 { sig = sig + 1; }` (line 6322). When parsing `0.00000000000000000001` (20 fractional zeros before `1`), `sig` stays `0`, so `den = den * 10` multiplies 20+ times, overflowing signed `int64` (`10^19 > 2^63-1`) and corrupting `den` into a negative/small number, causing `cycle num < den` / `cycle num >= (den * 2)` to hang forever. Scientific notation (`1e-5`) is also unimplemented.
- **Reproduction:** Compile `process main() -> int64 { float64 f = 0.00000000000000000001; yield to_i64(f); }` via `bin\qyn_native.exe _edge_f.ydv --ir-backend -o _edge_f.exe` -> `qyn_native.exe` hung indefinitely until terminated (`task-89968`).
- **Recommended Fix:** Bound `in_frac` scaling when `den` exceeds `900000000000000000` (1e18) or track decimal base-10 exponent explicitly without `int64` multiplication overflow, and reject or implement scientific exponent syntax cleanly.

### `F-02` — Quickstart Project Subdir CLI Failure (`RC=12`) & `qpk init` Manifest Clobber (`High`)
- **Files:** `tools/qpk_cli.ydv:1677-1692`, `tools/qyn_cli.ydv:141-150`, `tools/qyn_cli.ydv:275`, `tools/qyn_cli.ydv:326-375`, `docs/QUICKSTART_FOR_DEVS.md:62-70`
- **Root Cause:**
  1. `qpk init` without arguments overwrites `qadav.pkg` (`name = "my_qadav_app"`) and `src/main.ydv` without checking whether they already exist — clobbering `my_agent` created by `qyn_cli new my_agent`.
  2. `_qcli_run_compiler` searches only CWD `bin\qyn_native.exe` or PATH `qyn_native.exe` (ignoring `GetModuleFileNameA` directory), and `qyn_cli` passes `-I .qpk\deps -I stdlib -I internal\qadav_native` relative to CWD instead of relative to the SDK root.
  3. `qyn_cli version` hardcodes `"Qadav v2.2.1"` (`tools/qyn_cli.ydv:275`).
- **Reproduction (Live Verified):** Inside fresh clone:
  - `.\bin\qyn_cli.exe new my_agent` -> created `qadav.pkg` with `name = "my_agent"` (`RC=0`).
  - `cd my_agent; ..\bin\qpk.exe init` -> overwrote `qadav.pkg` to `name = "my_qadav_app"` (`RC=0`).
  - `Set-Content src\main.ydv "import io; process main() -> int64 { yield 0; }"` -> `..\bin\qyn_cli.exe build src\main.ydv -o my_agent.exe` failed with `RC=12` (`Compiler Error (code=12): imported module not found`).
- **Recommended Fix:** Fail cleanly or skip existing files in `qpk init` (unless `--force`); resolve `qyn_native.exe` & default `-I stdlib` / `-I internal\qadav_native` paths relative to `GetModuleFileNameA` SDK install dir; add SDK version source constant.

### `F-03` — Cross-Platform Native Execution (`Linux ELF64`, `macOS Mach-O 64`) Unverified & Non-General (`High`)
- **Files:** `internal/qadav_native/elf_emitter.ydv`, `internal/qadav_native/macho_emitter.ydv`, `tests/emit_cross_bins.ydv`, `.github/workflows/ci.yml`
- **Root Cause:** `qyn_native.ydv` does NOT emit Linux/macOS executables for general `.ydv` source files; `emit_cross_bins.ydv` hand-assembles 12 bytes of `sys_exit(42)` machine code (`macho_emitter.ydv:292` limits code to `<= 3,456` bytes in a single `__TEXT` page). Moreover, `ubuntu-latest` and `macos-15-intel` CI jobs in `.github/workflows/ci.yml` do not trigger on branch `ecosystem-hardening` (`on.push.branches: [main, develop]`) and were NOT run locally on Windows.
- **Recommended Fix:** Disclose honestly in `README.md` / `TOOLS_SPEC.md` that ELF64/Mach-O emitters are minimal payload container emitters (not full `--target` compiler backends yet), and trigger a GitHub Actions `workflow_dispatch` or PR check on `ecosystem-hardening` before merging to `main`.

### `F-04` — Live HTTPS/TLS Positive, Hostname-Mismatch & Untrusted-Root Validation Untested (`High`)
- **Files:** `tools/qpk_remote.ydv:323-424`, `tests/test_qpk_security_mission5.ydv:529-536`
- **Root Cause:** `qpk_remote.ydv` configures Win32 Schannel (`SCH_CRED_NO_DEFAULT_CREDS | SCH_CRED_AUTO_CRED_VALIDATION` + `host` in `InitializeSecurityContextA`), while `qpk serve` is HTTP-only. `T09` only connects `https://127.0.0.1:18946` to a plain-TCP socket that returns malformed HTTP, proving only immediate TLS handshake abort—not valid HTTPS certificate acceptance, SAN hostname mismatch rejection, expired certificate rejection, or self-signed CA rejection.
- **Recommended Fix:** Add an offline/loopback TLS test harness (or documented opt-in HTTPS endpoint integration test) validating `AcquireCredentialsHandleA` + `InitializeSecurityContextA` behavior on wrong-hostname and self-signed server certificates.

---

## 2. Medium-Severity Defects & Misalignments

### `F-05` — Uncommitted Working-Tree Modification & Self-Referential Report Omission (`Medium`)
- **Evidence:** `git status --short` shows `M docs/QUICKSTART_FOR_DEVS.md` (UTF-8 BOM removal `-# Qadav...` -> `+# Qadav...`); `QADAV_DEFECT_REMEDIATION_REPORT.md:14` still lists Stage 6 SHA as `*(current)*` rather than a finalized commit hash and claims repo cleanliness without mentioning this dirty file.

### `F-06` — Widespread Stale Claims Across Existing Tracked Documentation (`Medium`)
- **Evidence:**
  - `docs/QADAV_LANGUAGE_SPEC.md` (`v2.4`): Still says `11-GPR linear-scan`, `(Note: ir_opt_inline / ir_opt_leaf_save remain safely disabled)`, `errors code=2..25`, and omits `op=29..45` extensions / Area A hardening.
  - `docs/GUIDE.md`: Still instructs developers to write `network MyModel`, `learn MyModel`, `confident<float64>`, `explore<float64>` syntax, which has **0** matches in `compiler/qyn_native.ydv`.
  - `docs/TEST_AND_VERIFICATION_REPORT.md`: Still carries `v2.2.1` bootstrap metrics (`1150976 B`, `W0:6002481017326978929`) instead of `7f97d0d`'s `1183232 B` (`W0:220356904413447401`), plus old `12/12` stdlib summary.
  - `tools/qadav_release.ydv`: Still stages `dist\qadav-v2.0.0-windows-x64\` and labels the SDK `Qadav v2.0.0`.

### `F-07` — Partial 25-Patent Evidence & False Compiler-Syntax Attribution (`Medium`)
- **Evidence:** `docs/PATENT_IMPLEMENTATION_MATRIX.md` rows #2 (`concept`, `decompose`) and #3 (`quasi`, `◄/〇/►`) state `"syntax in compiler"`. `git grep -i -E "quasi|concept|decompose" -- compiler/` returned **0 matches**. Additionally, `tests/test_25_patents_full.ydv` prints `PATENTS_25_FULL_PASS=25/25`, even though 9 patents (#2, #3, #4, #6, #11, #14, #23, #24, #25) are tested only by proxy math (`2*3*5==30`, `-1+1==0`) or shared `ttpcr_mint_witness` calls inside `PAT25`.

### `F-08` — CI Workflow Misses Critical Hardening Suites & QNMF Evaluations Are Synthetic/Internal (`Medium`)
- **Evidence:** `.github/workflows/ci.yml` executes only `qadav_boot`, `qadav_ci_runner`, `qadav_stdlib_verify`, and `emit_cross_bins`, omitting `qadav_100_tests`, `qadav_zero_loophole_audit`, `test_25_patents_full`, `qnmf_v8_eval`, `test_qpk_security_mission5`, `test_ecosystem_closure_mission6`, `app01..13`, and all 5 `test_area_*` suites. Separately, `tests/qnmf_v8_eval.ydv` and `tests/test_p9_breakthrough.ydv` benchmark `QNMF-v8+` only against Qadav's internal unoptimized `stdlib/transformer_native.ydv` on small synthetic tasks (`seq_len=16` LM, deterministic sequences), not real external datasets or PyTorch/Rust baselines.

### `F-09` — Unexercised Stdlib Module `qnmf_cognition.ydv` (`Medium`)
- **Evidence:** Importer scan across `tests/`, `examples/`, and `tools/` found `0 importers` for `stdlib/qnmf_cognition.ydv` (`6,402 B`) and `stdlib/qadav_dll_exports.ydv` (`2,734 B`). Consequently, `qnmf_cognition.ydv` is syntax-checked (`--check`), never runtime-verified (`QADAV_STDLIB_COMPLETENESS_REPORT.md` omits this gap).

---

## 3. Low-Severity Defects

### `F-10` — Stale `bin/` Leftovers & `qadav_build` Relative Tool/Output Hardcoding (`Low`)
- `bin/` contains `~90+` gitignored leftovers (`qyn.exe`, `qyn.pdb`, `stage1_qyn.exe`, `_gate_*.obj`). `tools/qadav_build.ydv:274-279` hardcodes `"bin\\qyn_native.exe "` and output `"qadav_build_out.exe"` without `-o` override.

### `F-11` — Split-Line Diagnostic in `qyn_cli` Hints (`Low`)
- `tools/qyn_cli.ydv:161`: `emit "[qyn_cli] Hint (code="; emit rc; emit "): ";` inserts a newline after `rc` because integer `emit` writes a trailing newline, outputting `[qyn_cli] Hint (code=12\n): ...`.
