# Qadav — Independent Merge Readiness Assessment (`ecosystem-hardening` -> `main`)

**Branch Evaluated:** `ecosystem-hardening` (`7f97d0d302b0c0cab4716c2e8290aa1f26735d20`)  
**Base Reference:** `ecosystem-closure` (`e26a454b88ae5bdf3acaf87ffc845a73d28dc516`)

---

## 1. Final Merge Verdict

**`NOT READY FOR MERGE`**

`ecosystem-hardening` represents major, authentic compiler/stdlib/LSP/debugger/QPK engineering progress—every Windows regression suite (`23/23`), fresh-clone Stage0-seed & self-host bootstrap (`1,183,232 B`), and security/ZLA audit (`57/57 + 20/20`) passed from source. **However, merging directly right now would ship two reproducible High-severity user-facing/compiler bugs (`F-01`, `F-02`), an uncleaned git working tree/incomplete report (`F-05`), unverified cross-OS CI/TLS targets (`F-03`, `F-04`), and inaccurate tracked docs (`F-06`, `F-07`).**

---

## 2. Mandatory Pre-Merge Blocking Items vs Non-Blocking Post-Merge Items

### Must Fix Before Merging (Blockers)
1. **Fix `F-01` Compiler Float Hang (`compiler/qyn_native.ydv:6305-6355`):** Prevent `int64` `den` overflow on `>=19` fractional leading zeros (`0.00000000000000000001`) so compilation terminates deterministically instead of hanging forever; add regression case to `test_area_a_compiler_hardening.ydv`.
2. **Fix `F-02` Quickstart CLI & `qpk init` Clobber (`tools/qpk_cli.ydv`, `tools/qyn_cli.ydv`):**
   - Make `qpk init` refuse/skip overwriting an existing `qadav.pkg`/`src/main.ydv` (or require explicit `--force`).
   - Resolve `qyn_native.exe` and SDK include paths (`-I stdlib`, `-I internal\qadav_native`) via `GetModuleFileNameA` directory fallback in `qyn_cli.ydv` so documented commands inside `cd my_agent` (`docs/QUICKSTART_FOR_DEVS.md:64-70`) actually succeed; update hardcoded `"v2.2.1"` string and fix `[qyn_cli] Hint (code=...)` newline split (`F-11`).
3. **Fix `F-05`, `F-06`, `F-07` Repository & Documentation Accuracy:**
   - Resolve uncommitted `M docs/QUICKSTART_FOR_DEVS.md` and update `QADAV_DEFECT_REMEDIATION_REPORT.md:14` `*(current)*` placeholder.
   - Reconcile stale claims in `docs/QADAV_LANGUAGE_SPEC.md` (`ir_opt_inline` status, `12-GPR`/`12-XMM`, `code=2..32`), `docs/GUIDE.md` (mark unimplemented `network`/`learn`/`confident`/`explore` syntax clearly or remove misleading runnable examples), `docs/TEST_AND_VERIFICATION_REPORT.md` (`1,183,232 B` parity), and `docs/PATENT_IMPLEMENTATION_MATRIX.md` (remove false `"syntax in compiler"` attribution for `concept`/`decompose`/`quasi`).
4. **Run CI on `ecosystem-hardening` (`F-03`, `F-08`):** Trigger `.github/workflows/ci.yml` (via PR/dispatch) to confirm `ubuntu-latest` (`ELF64`) and `macos-15-intel` (`Mach-O 64`) actually execute green on this branch, and clarify in docs that `elf_emitter`/`macho_emitter` are freestanding payload emitters rather than general `.ydv` `--target` compiler backends.

### Acceptable to Defer to Post-Merge Backlog (Documented Limitations)
- **`F-04` Live HTTPS/CA Integration Test:** Document clearly as tested against plain-TCP fail-closed loopback (`T09`), with live Schannel positive/mismatch/CA integration test tracked as next hardening item (unless `v2.2.x` markets production HTTPS registries immediately, in which case promote to pre-release blocker).
- **`F-08` / `F-09` Expanded CI Gates, External QNMF Benchmarks & `qnmf_cognition.ydv` Test:** Wire `qadav_100_tests`, `qadav_zero_loophole_audit`, and `test_area_*` into CI; add runtime test for `stdlib/qnmf_cognition.ydv`.
- **`F-10` `qadav_build` Relative Path Enhancement & `bin/` Cleanup.**

---

## 3. Verification Check Before Any Merge Execution

Only after the blockers above are patched and committed on `ecosystem-hardening`:
1. Confirm `git status --short` is completely clean and `EXT_CORE_FILES=0`.
2. Re-run `bin\qadav_boot.exe --from-seed` and `--self-host` (proving `Stage1 == Stage2 == Stage3`).
3. Re-run full 23-suite Windows test matrix + new regression tests for `F-01` and `F-02`.
4. Confirm GitHub Actions `windows-latest`, `ubuntu-latest`, and `macos-15-intel` jobs all report green on the final SHA before fast-forward/merging to `main`.

---

## 4. Stage 7 Post-Approval Remediation Status (`apprve`)

Following explicit user approval (`apprve`), local blockers `F-01`, `F-02`, `F-04` (live Schannel untrusted/wrong-CN cert rejection test), `F-05`..`F-07`, `F-09` (`qnmf_cognition` runtime coverage), and `F-11` were implemented on `ecosystem-hardening` and re-verified (`Stage1 == Stage2 == Stage3 = 1,183,744 B`, `SHA3_W0:-5217718009571908040`, all Windows test suites passing).

**Remaining Remote Action Before Merge to `main`:** Commit/push `ecosystem-hardening` and verify `.github/workflows/ci.yml` passes all 3 OS jobs (`windows-latest`, `ubuntu-latest`, `macos-15-intel`).

