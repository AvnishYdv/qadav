# M118 Baseline Forensic Audit (Phase 0)

**Starting Commit:** `c693a647509604c9f62b377589f8c9e50bd8c5a8` (`main`, clean single worktree)  
**Host Environment:** Windows x64 (`10.0.19045`), `Intel(R) Core(TM) i5-6200U CPU @ 2.30GHz`, CPU-only.

---

## 1. Historical Reconciliation (M89–M117)

- **M116 Phase 0D vs Phase 0G Contradiction Reconciled:**
  - In `4fe24ba` / Phase 0G (`430429c`), combined dual-worker `CreateThread` crashed with `0xC0000005` (`SEC-0D-01`).
  - Root cause was fixed in `72c306a` ([compiler/qyn_regalloc.ydv](file:///c:/Users/avnis/Downloads/Qadav/compiler/qyn_regalloc.ydv#L861-L864): `LEA_FN` `coff_fn+4` vs `coff_fn+8` swap), verified by `P0D_04c_DualWorker_CreateThread_Combined` (`7/7 PASS` in `test_m116_phase0d.ps1`).
- **M116 Phase 0E Legacy `qyn.exe` Scripts Reconciled:**
  - The 4 legacy scripts (`test_sha3_fips202.ps1`, `test_arena_safety.ps1`, `test_native_concurrency.ps1`, `test_native_collections.ps1`) were migrated to pure `bin/qyn_native.exe --ir-backend` in `58ee4f0` (`4/4 PASS`).
- **M117 `QNMF-v5` Verified:**
  - [stdlib/qnmf_v5.ydv](file:///c:/Users/avnis/Downloads/Qadav/stdlib/qnmf_v5.ydv) (`3.06×` forward / `2.91×` training speedup at `seq=256`, `40.0%` 5-seed LM vs `58.75%` `NativeTransformer`, `<1e-9` FD error).

---

## 2. M118 Baseline Defect Register

| ID | Source Path & Function | Reproduction Command | Observed Baseline Output | Severity | Acceptance Criteria |
|---|---|---|---|---|---|
| `M118-01` | `compiler/qyn_native.ydv` (`_qyn_is_ir_compatible` L8245, `_ir_be_parse_ty`, `record_init`, `variant_init`, `match`) | `qyn_native.exe box.ydv --ir-backend` | `rc=24` (generic `record<T>`/`variant<T>` gated out) | **High** | Generic `record<T>`, `Pair<K,V>`, `variant<T>`, `match`, arity/bound errors compile & run under `--ir-backend` without legacy fallback |
| `M118-02` | `internal/qadav_native/elf_emitter.ydv` | `wsl -l -v` | `WSL_RC=1` (no Linux distro/Docker on host; CI is `windows-latest`) | **Blocked (Host)** | Mark `BLOCKED` on Windows host; provide external Linux reproduction commands |
| `M118-03` | `internal/qadav_native/macho_emitter.ydv` | Host OS check | No macOS host/runner | **Blocked (Host)** | Mark `BLOCKED / NOT VERIFIED` |
| `M118-04` | `internal/qadav_native/distributed.ydv`, `stdlib/dist_sched.ydv` | Host topology check | Single physical laptop (no 2nd physical node) | **Blocked (Host)** | Mark `BLOCKED` (never count localhost as multi-machine) |
