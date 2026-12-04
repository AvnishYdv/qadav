# QADAV M116 — PHASE 0E STANDARD LIBRARY & DEVELOPER ECOSYSTEM ISSUE LEDGER

**Baseline Commit:** `4fe24babf94bcb421455c415dd706530d118841d` (M116 Phase 0D)  
**Compiler:** `bin/qyn_native.exe` (`SHA256=99F36A5A1189822ECBFDA6F3320FC35CBB85886D1BE9C073D1FD43D67F00BE36`)  
**Verification Script:** `scripts/test_m116_phase0e.ps1` (**33 passed, 0 failed**)

---

## 1. Fixed 24-Gate Acceptance Matrix (Software-Solvable Denominator)

| Classification | Count | Share | Notes |
|---|---:|---:|---|
| **Implemented and Runtime Verified** | **23** | **95.83%** | Compiled and executed in real `.ydv` / tool workflows with positive & negative checks |
| **Partial** | **1** | **4.17%** | `EC-24`: Generic stdlib modules (`Option<T>`, `Result<T,E>`, `Vec<T>`, `Map<K,V>`, `TextMap<V>`, `Set<T>`, `iterator`) runtime-verified on `--legacy-emitter` only (`rc=24` under `--ir-backend`) |
| **Compile-Only** | **0** | **0.00%** | Every matrix gate was runtime-verified |
| **Unsupported** | **0** | **0.00%** | — |
| **Platform Blocked** *(separate)* | **2** | *Excluded from software denominator* | Linux ELF64 tool execution (`WSL_RC=50`) and macOS Mach-O 64 execution (no Apple host) |

### Implemented and Runtime Verified Gates (23 / 24)
- `EC-01`: `stdlib/string.ydv` — `str_byte_len`, `utf8_is_valid` (truncated 2/3/4-byte OOB fix, overlong/surrogate checks), `utf8_char_count`, `text_concat`, `text_equals`, `is_empty_text`, null guards (`--ir-backend`).
- `EC-02`: `stdlib/math.ydv` — `pow_i64` (negative exponents & O(log n)), `is_prime_i64` (overflow-safe `d <= n / d`), `abs_i64`/`gcd_i64` (`INT64_MIN`), `abs_f64(-0.0)`, `lerp_f64` (`--ir-backend`).
- `EC-03`: `stdlib/collections_rt.ydv` — `StringBuilder` (`sb_append_cstr`, `sb_append_i64` `INT64_MIN`, freed/null guards), `Queue_i64`, `Stack_i64` (`--ir-backend`).
- `EC-04`: `stdlib/collections.ydv` — `map_hash_key`, `map_probe_linear`, growth overflow guards (`--ir-backend`, standalone `rc=1`).
- `EC-05`: `stdlib/option.ydv` & `stdlib/result.ydv` — `Option<T>` / `Result<T, E>` (`--legacy-emitter`).
- `EC-06`: `stdlib/vec.ydv` & `stdlib/set.ydv` — `Vec<T>` / `Set<T>` (`--legacy-emitter`).
- `EC-07`: `stdlib/map.ydv` — `Map<K,V>` (`map_put`/`map_get`/`map_remove`) and `TextMap<V>` (70% load-factor `_tmap_rehash` + tombstone reuse, tested with 18+ keys on `--legacy-emitter`).
- `EC-08`: `stdlib/iterator.ydv` — generic iterator helpers (`--legacy-emitter`).
- `EC-09`: `stdlib/filesystem.ydv` & `stdlib/io.ydv` — file create/write/read/exists/size/delete, `emit_text_val`, error propagation on missing/unwritable paths (`--ir-backend`).
- `EC-10`: `stdlib/json.ydv` — JSON parser/serializer, escaping (`\"`, `\\`, `\n`, `\t`, `\r`), Unicode/UTF-8, nested objects/arrays, malformed input rejection, round-trip (`--ir-backend`).
- `EC-11`: `stdlib/csv.ydv` — CSV parser & writer/serializer, quoting, `,`/`;` delimiters, `\n`/`\r\n`, escaped quotes `""`, empty fields, round-trip (`--ir-backend`).
- `EC-12`: `internal/qadav_native/sha3.ydv` — FIPS-202 SHA3-256 KATs (`""`, `"abc"`, 200B multi-block), `sha3_ct_compare`, null/negative guards (`--ir-backend`).
- `EC-13`: `internal/qadav_native/sha3.ydv` — FIPS-202 SHA3-512 KATs (`""`, `"abc"`, 200B multi-block), `sha3_512_ct_compare`, null/negative guards (`--ir-backend`).
- `EC-14`: `stdlib/nn_native.ydv` — `mlp_save_checkpoint` / `mlp_load_checkpoint` staged `<path>.tmp` atomic write + round-trip (`--ir-backend`).
- `EC-15`: `stdlib/nn_native.ydv` — checkpoint missing (`-1`), bad `QMDL` magic (`-2`), FNV-1a bit-flip corruption (`-3`), truncated/trailing (`-4`), bad version (`-5`), dim mismatch (`-6`) (`--ir-backend`).
- `EC-16`: `tools/qyn_cli.ydv` (`bin/qyn_cli.exe`) — `doctor`, `check` (valid/invalid/missing), `build`, `run`, invalid args (`rc=1`), quoted args & `PATH` fallback.
- `EC-17`: `tools/qadav_lsp.ydv` (`bin/qadav_lsp.exe`) — `Content-Length` JSON-RPC `initialize`, `initialized`, `didOpen`, `didChange` (`publishDiagnostics` with real compiler diagnostic), `completion`, `shutdown`, `exit`.
- `EC-18`: `tools/qadav_dbg.ydv` (`bin/qadav_dbg.exe`) — normal exit, Unicode `process helper⦅⦆` `.qdbg` map, runtime trap `exit_code=99` (`ARRAY_BOUNDS_OOB`).
- `EC-19`: `tools/qpk_cli.ydv` (`bin/qpk.exe`) — `init`, `lock`, `verify` (clean/tampered/malformed), path traversal rejection (`rc=4`).
- `EC-20`: `tools/qadav_build.ydv` (`bin/qadav_build.exe`) — missing manifest (`rc=2`), cache miss (`rc=10`), cache hit (`rc=0`), `--clean` (`rc=10`).
- `EC-21`: Combined multi-module `.ydv` user program (`filesystem` + `json` + `csv` + `string` + `math` + `sha3`, `--ir-backend`).
- `EC-22`: Malformed input fuzzing (JSON, CSV, UTF-8) without crashes (`--ir-backend`).
- `EC-23`: Existing ecosystem regression parity (`test_m115_v1_release_audit.ps1`, `test_m103_ecosystem.ps1`, `test_m110_dll_gc_ckpt_avx2.ps1`, `test_sha3_fips202.ps1`, `test_hashmap_collisions.ps1`, `test_native_collections.ps1`, `test_p12_type_and_crypto.ps1`, `test_p15_ecosystem.ps1`, `test_p16_ecosystem.ps1`, `test_p17_ecosystem.ps1` — 10/10 PASS).

### Partial / Remaining Issues
- `EC-24` (**Partial**): Generic stdlib modules (`Option<T>`, `Result<T, E>`, `Vec<T>`, `Map<K, V>`, `TextMap<V>`, `Set<T>`, `iterator`) fail under `--ir-backend` (`rc=24`) until compiler generic record/variant monomorphization is added to the Unified IR backend; they pass under `--legacy-emitter`.
- `stdlib/collections.ydv` defines `process main()` for standalone hash stress (`test_hashmap_collisions.ps1`), so it cannot be `import`ed into another program that defines `main()`.
- `TextMap<V>` in `stdlib/map.ydv` supports `tmap_new`, `tmap_put`, `tmap_get` (no `tmap_remove` API; `map_remove` exists for `Map<K, V>`).
- `text_concat` allocates via `VirtualAlloc` without automatic reclamation.
