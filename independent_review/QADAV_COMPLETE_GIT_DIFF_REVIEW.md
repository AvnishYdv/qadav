# Qadav — Complete Git Diff Review (`e26a454..7f97d0d`)

**Diff Summary (`git diff --stat e26a454..7f97d0d`):** `71 files changed, 5236 insertions(+), 1426 deletions(-)` across `6` commits (`b068f95` .. `7f97d0d`), plus `1` uncommitted change (`M docs/QUICKSTART_FOR_DEVS.md`, UTF-8 BOM removal).

---

## Area A — Compiler, IR, Regalloc & Linker (`compiler/*.ydv`, `internal/qadav_native/macho_emitter.ydv`)

- **`compiler/qyn_native.ydv` (+167/-55 approx):**
  - **Genuine Improvements:**
    - Upgraded CLI source buffer (`1MB` -> `4MB` at lines 880-886) and output PE buffer (`256KB` -> `2MB` at line 825).
    - Fixed diagnostic code formatting >= 100 (`qyn_write_diag:7015-7025`) and added codes `27-32`.
    - Distinguished `raw_ptr` (`qtype=3`) from `text` (`qtype=4`) in `_ir_be_parse_ty`, `_ir_be_block`, and `_ir_be_type_compat` (lines 7933-7944). Rejected float-to-int, text-to-int/float, incompatible records/arrays, undeclared statements, break/continue outside loops (`j_tgt <= 0`), and invalid tokens (`_ir_be_err` line 8945).
    - Extended string read-data cap `65500` -> `520000` (line 7974) and preserved generic bindings across specialization calls (`_ir_be_spec_fn`).
  - **Defect Discovered (`F-01`):** `qyn_parse_float_bits` (`compiler/qyn_native.ydv:6305-6355`) increments `sig` only `when num > 0`. Literals like `0.00000000000000000001` keep `sig == 0`, executing `den = den * 10` >19 times, overflowing signed `int64` and causing an **infinite hang** (`task-89968` repro). Scientific notation (`1e-5`) is still rejected by `qyn_lex`.
  - **Nuance (`F-10`):** `qyn_native.exe --check` without `--ir-backend` relies on `_qyn_is_ir_compatible` heuristic (lines 8953-8995); if unsupported legacy tokens exist, IR backend checks are skipped silently.
- **`compiler/qyn_ir.ydv`:** Fixed `ir_verify` `VirtualFree(term_seen)` leaks on all early-return paths (`op < 0 || op > 45`, lines 130, 278-282) and guarded shift folding against UB (`0 <= v2 < 64`, lines 2455-2456).
- **`compiler/qyn_regalloc.ydv`:** Fixed active register count bug on reuse (`when free_r != rj`, line 484) and upgraded `op=29 AVX2_CPUID` (lines 1823-1844) to validate OSXSAVE (`ECX[27]`) + `XGETBV` `XCR0[2:1] == 11` before leaf `7` ECX=0! Real hardware safety fix.
- **`compiler/qyn_linker.ydv`:** Expanded `.rdata` buffer (`256KB` -> `512KB`), section kind/base arrays (`64B` -> `128B`), and fixed `text sp = obj_paths[i]` typing (`line 517`).
- **`internal/qadav_native/macho_emitter.ydv`:** Replaced silent truncation `i < code_len && i < 3456` with explicit error return `-4` + `VirtualFree` when `code_len < 0 || code_len > 3456` (lines 292-295).

## Area B & G — Bootstrap, Build Cache & Developer CLI (`tools/qadav_{boot,build}.ydv`, `tools/qyn_cli.ydv`)

- **`tools/qadav_boot.ydv`:** Added `_boot_verify_seed_sha256` calling Windows `BCrypt.dll` via `LoadLibraryA`/`GetProcAddress`/`call_ptr` against `bootstrap\stage0\SEED_SHA256.txt` before Stage0 seed execution; verified `--from-seed`, `--self-host`, and tamper fail-stop (`RC=14`).
- **`tools/qadav_build.ydv`:** Added `--check-only` (no premature cache write), `--build`, `_qb_hash_local_imports` recursive local-import scanner (depth <= 4), compiler binary hash folding (`bin\qyn_native.exe`), and `dep.<name>` `.qpk\deps\` hashing.
  - **Limitation (`F-10`):** `_qb_run_compile` hardcodes `"bin\\qyn_native.exe "` and output `"qadav_build_out.exe"`.
- **`tools/qyn_cli.ydv`:** Added `new`, `init`, `version`, `-o`/`-I` flag forwarding, and `VirtualFree` cleanup.
  - **Defect (`F-02`, `F-11`):** Hardcodes `"Qadav v2.2.1"` (`line 275`), resolves `bin\qyn_native.exe` and `-I stdlib` relative to CWD instead of binary dir (breaking `docs/QUICKSTART_FOR_DEVS.md:64-68` subdir build on stdlib imports -> `RC=12`), and splits `[qyn_cli] Hint (code=12\n): ...` across two lines (`line 161`).

## Area C — Standard Library (`stdlib/*.ydv` & `internal/qadav_native/*.ydv`)

- **Real Hardening Confirmed:**
  - `stdlib/filesystem.ydv` (+315 lines): 64-bit `GetFileSizeEx`, `fs_free_buf`, `fs_getcwd`, `fs_getenv`, `fs_setenv`, `fs_is_dir`, `fs_rename`, `fs_list_dir`, `path_{join,basename,dirname,ext}`.
  - `stdlib/string.ydv` (+218 lines): `INT64_MIN` + overflow checks in `text_to_int`/`int_to_text`, `str_{slice,trim,starts_with,ends_with,contains,split}`, null checks in `str_find_fast_n`.
  - `stdlib/math.ydv` (+236 lines), `statistics.ydv` (+150 lines), `linear_algebra.ydv` (+160 lines), `time.ydv` (+95 lines), `json.ydv` (+131 lines), `csv.ydv`, `http.ydv`, `sort.ydv`: Arbitrary-length vectors/matrices/stats, IEEE-754 `floor/ceil/exp/ln/log2/log10/tan/atan/pow`, `INT64_MIN` & overflow-safe CSV/JSON parsing, strict `http_parse_content_length` duplicate/prefix checks.
  - `stdlib/map.ydv`, `vec.ydv`, `set.ydv`, `concurrency.ydv`, `ed25519.ydv`, `internal/qadav_native/wots.ydv`, `sha3.ydv`: `double-free` safety, grow-before-write in `vec`, `EBUSY` on active channel destroy, `ed25519` small-order torsion point rejection + `BCryptGenRandom` CSPRNG + secret zeroization, `wots` CSPRNG keygen replacing fixed PRNG seed, `sha3` OOM guards + `VirtualFree`.
  - **Audit Gap (`F-09`):** `stdlib/qnmf_cognition.ydv` was untouched and still has `0` test callers. `stdlib/qnmf_agent.ydv` & `tests/qadav_zero_loophole_audit.ydv` aligned `call_ptr` declarations to 9 args + `FreeLibrary`.

## Area D & E — LSP & Debugger (`tools/qadav_lsp.ydv`, `tools/qadav_dbg.ydv`)

- **`tools/qadav_lsp.ydv` (+636/-~):** Upgraded to `textDocumentSync: 2` incremental range edits (`_lsp_apply_didchange`), UTF-16 character indexing, `/* */` & Unicode delimiter handling in span/formatters, `didClose` state `2` symbol preservation with slot recycling (`32` max), `workspace/symbol`, multi-diagnostic compiler errors, and `>64KB` Content-Length drain (`-32600` without process exit). All verified live via `tests/test_area_de_lsp_dbg.ydv`.
- **`tools/qadav_dbg.ydv` (+324/-~):** Expanded `.qdbg` function/variable name buffers (`64B` -> `96B` stride), dynamic PE `.text` RVA bounds detection, recursive `n` (step-over via frame RBP), `finish` (step-out), `bl`/`del`/`clear` breakpoint management, `VirtualFree` cleanup. Verified live in `test_area_de_lsp_dbg.ydv`.

## Area F — Package Manager & Security (`tools/qpk_{cli,remote,trust}.ydv`)

- **`tools/qpk_trust.ydv` & `tools/qpk_cli.ydv`:** Case-insensitive hex matching (`_qt_cstr_eq_ci`), block resurrecting `ROTATED` keys, `_qt_zeroize` secret cleanup across error/success exits, `require_signed=1` downgrade lock persistence, direct manifest ghost-dep verification even without `index.db`, and reparse/junction attribute checks (`0x400`).
  - **Defect (`F-02`):** `qpk init` without arg still unconditionally overwrites `qadav.pkg` and `src/main.ydv` (`tools/qpk_cli.ydv:1677-1692`).
- **`tools/qpk_remote.ydv`:** Domain+length-framed `QPK2` SHA3-256 (`"QPK2" || le64(sz1) || buf1 || le64(sz2) || buf2`), Schannel `SEC_I_CONTEXT_EXPIRED` trailing-plaintext extraction + `SEC_I_RENEGOTIATE` fail-stop, `qt_keyring_check` enforcement on `/v1/publish` signed packages.
  - **Gap (`F-04`):** Live TLS positive/cert-mismatch handshakes unverified.

## Area H — Documentation & New Tests (`README.md`, `docs/*`, `tests/test_area_*.ydv`, `QADAV_*.md`)

- **5 New Area Regression Suites (`tests/test_area_{a,bg,c,de,f}*.ydv`):** Real, non-trivial tests; all 5 compiled fresh from source and passed (`RC=0`).
- **Docs Updated:** `README.md`, `docs/{SETUP,TOOLS_SPEC,QUICKSTART_FOR_DEVS,STDLIB,GUIDE}.md`.
- **Unresolved Documentation Drift (`F-05`, `F-06`, `F-07`):** `docs/QUICKSTART_FOR_DEVS.md` has uncommitted BOM edit; `docs/QADAV_LANGUAGE_SPEC.md`, `docs/TEST_AND_VERIFICATION_REPORT.md`, `docs/GUIDE.md` (`network`/`learn`), and `docs/PATENT_IMPLEMENTATION_MATRIX.md` (`concept`/`decompose`/`quasi` claimed `in compiler`) still contain stale or inaccurate statements.
