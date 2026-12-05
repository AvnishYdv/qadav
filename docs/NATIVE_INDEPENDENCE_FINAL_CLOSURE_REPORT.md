# Native Independence Closure — Final Forensic Report

**Date:** 2026-12-05  
**Baseline Audited:** `ff4c81888af66679d7be748e6c45a9dee14ec3b2` (`main`)  
**Final Verdict:** **PARTIALLY CLOSED**

---

## A. Executive Summary
Qadav's Windows x64 compiler (`compiler/*.ydv`), runtime (`stdlib/*.ydv`), 3-stage bootstrapper ([tools/qadav_boot.ydv](../tools/qadav_boot.ydv)), and native CI runner ([tests/qadav_ci_runner.ydv](../tests/qadav_ci_runner.ydv)) run **100% natively via `cmd.exe`** with **zero PowerShell** and **zero Clang/LLVM/LLD/GCC/MSVC/Python/Go/Rust** invocations. However, the mission remains **PARTIALLY CLOSED** because: (1) Stage 0 still requires the checked-in precompiled seed `bootstrap/stage0/qyn_stage0_seed.exe`, (2) live GitHub Actions workflow execution is `NOT VERIFIED` locally, and (3) independent second-machine verification and Linux/macOS/QPU targets are `BLOCKED`.

## B. Previous Defects Fixed
1. `tools/qadav_boot.ydv` missing `WaitForSingleObject` / `GetExitCodeProcess` / cleanup checks -> **FIXED** (handles `WAIT_OBJECT_0=0`, `WAIT_TIMEOUT=258`, `WAIT_FAILED`, `GetExitCodeProcess` API status, and `_boot_cleanup()`).
2. `tests/qadav_ci_runner.ydv` `_ci_write_src` & `_ci_exec` missing `WriteFile`/byte-count/`CloseHandle` and wait/exit-code checks -> **FIXED**.
3. `CI-05` only compiled & deleted DLL without inspecting export table -> **FIXED** (reads generated DLL bytes and validates DOS/PE32+/AMD64/`IMAGE_FILE_DLL`/DataDirectory[0]/`.edata`/EAT/ENT/EOT/`"q_add\0"` + `fn_rva > 0`; live `LoadLibraryA` call `NOT IMPLEMENTED` in runner).
4. Broken `file:///c:/Users/...` links in `docs/` and `README.md` (`16` files) -> **FIXED** (`0` remaining).
5. M70–M118 historical coverage & current HEAD dependency scan -> **FIXED** (full matrices added with honest `VERIFIED`/`PARTIAL`/`NOT VERIFIED`/`BLOCKED` statuses).

## C. Code Changes
- [tools/qadav_boot.ydv](../tools/qadav_boot.ydv): Hardened `_boot_exec`, added `_boot_cleanup`, full 4-word SHA3-256 output, explicit Stage 0 seed notice.
- [tests/qadav_ci_runner.ydv](../tests/qadav_ci_runner.ydv): Hardened `_ci_write_src` & `_ci_exec`; added real PE32+ `.edata` / `"q_add"` export verification in `CI-05`.
- `docs/NATIVE_*.md`, `docs/PROGRESS_LEDGER.md`, `README.md`, and 15 `docs/*.md`: Removed `file:///c:/Users/...` absolute links, updated matrices, gates, and raw evidence.

## D. Test Evidence (Executed via `cmd /c`, Zero PowerShell)
Command:
`cmd /c "bootstrap\stage0\qyn_stage0_seed.exe tools\qadav_boot.ydv -I internal\qadav_native --ir-backend -o bin\qadav_boot.exe && bin\qadav_boot.exe && bin\qyn_native.exe tests\qadav_ci_runner.ydv --ir-backend -o bin\qadav_ci_runner.exe && bin\qadav_ci_runner.exe"`
- `qadav_boot.exe`: `rc=0`, `Stage1==Stage2==Stage3` (`1,199,616 B`, `SHA3 w0=687062178481556681`).
- `qadav_ci_runner.exe`: `rc=0`, `CI-01..CI-06` all `PASS` (`BENCH_INT50M_MS:329`, `BENCH_AVX2_20K_MS:31`, `BENCH_QNMF_V5_N512_MS:203`, `BENCH_TRANSFORMER_N512_MS:1844`).

## E. Historical Coverage
See [NATIVE_REGRESSION_AND_SECURITY_EVIDENCE.md](NATIVE_REGRESSION_AND_SECURITY_EVIDENCE.md) (full M70–M118 table).

## F. Dependency Audit
See [NATIVE_INDEPENDENCE_DEPENDENCY_MATRIX.md](NATIVE_INDEPENDENCE_DEPENDENCY_MATRIX.md) (`0` `.ps1`/`.psm1`/`.sh`/`.h`/`.obj`/`.c`/`.py`/`.rs`/`.go` tracked; only Win32 OS APIs + checked-in Stage 0 seed).

## G. Bootstrap Evidence
See [NATIVE_SELF_HOSTING_BOOTSTRAP_CLOSURE.md](NATIVE_SELF_HOSTING_BOOTSTRAP_CLOSURE.md).

## H. GitHub Actions
`GITHUB ACTIONS: NOT VERIFIED` (workflow [.github/workflows/ci.yml](../.github/workflows/ci.yml) updated to `shell: cmd`, awaiting live GitHub Actions execution after push).

## I. Independent Verification
`BLOCKED` (single Windows x64 host only; no second physical Windows x64 machine available).

## J. Final Acceptance Table (G1–G12)

| Gate | Requirement | Status | Evidence |
|---|---|---|---|
| G1 | Native compiler compiles real source | **PASS** | `qyn_native.exe` (`fns=252`) compiles `qadav_ci_runner.ydv` & `qadav_native_suite.ydv` |
| G2 | Native code generation produces executable output | **PASS** | `CI-01..CI-06` native PE32+ EXEs execute |
| G3 | Native linker produces real PE32+ output | **PASS** | `qyn_linker.ydv` + PE32+ `.edata`/`.idata` verified |
| G4 | DLL export table & `q_add` verified from binary | **PARTIAL** | Static PE32+/.edata/EAT/ENT/EOT/`q_add` `PASS` (`CI-05`); live `LoadLibraryA` `NOT IMPLEMENTED` in runner |
| G5 | Runtime tests pass via real execution | **PASS** | `CI-01`, `CI-04`, `CI-06` (`rc=0`/`99`) |
| G6 | Bootstrap process error & timeout handling | **PASS** | `qadav_boot.ydv` checks `CreateProcessA`, `WaitForSingleObject`, `GetExitCodeProcess`, `_boot_cleanup` |
| G7 | Stage1/2/3 reproducibility hashes | **PASS** | `1,199,616 B`, SHA3 `w0=687062178481556681`, byte-for-byte equal |
| G8 | Historical M70–M118 coverage matrix | **PASS** | [NATIVE_REGRESSION_AND_SECURITY_EVIDENCE.md](NATIVE_REGRESSION_AND_SECURITY_EVIDENCE.md) |
| G9 | Current repository dependency scan | **PASS** | [NATIVE_INDEPENDENCE_DEPENDENCY_MATRIX.md](NATIVE_INDEPENDENCE_DEPENDENCY_MATRIX.md) |
| G10 | GitHub Actions live run verified | **NOT VERIFIED** | Pending live GitHub run on push |
| G11 | Independent second-machine verification | **BLOCKED** | Single Windows x64 host only |
| G12 | Documentation & raw evidence consistent | **PASS** | `0` broken `file:///` links, exact raw outputs recorded |

## K. Remaining Work
1. Observe live GitHub Actions run (`G10`) after pushing this commit.
2. Verify on a second independent Windows x64 machine (`G11`).
3. Add `LoadLibraryA`/`GetProcAddress` to `--ir-backend` IAT if live in-process DLL execution inside `qadav_ci_runner.ydv` is desired (`G4` full).
4. Restore multi-object COFF linker test into `qadav_ci_runner.ydv`.

## L. Final Git Commit
Committed and pushed on `main` (see `git log -n 1`).
