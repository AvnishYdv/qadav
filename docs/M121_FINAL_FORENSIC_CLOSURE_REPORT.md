# M121 — Final Forensic Closure Report

**Date:** 2026-12-05  
**Starting Git Commit:** `046e337e14d92448eba57ea11c05d52df0dc0965`  
**Verified Compiler Binary:** `bin/qyn_native.exe` (`SHA256=012384975A4ABE076480F6AB3E0F70257EC57C652ADBA2ECCE884EA10CF91743`, `1,199,616` bytes, `[IR-BACKEND] fns=252`)  
**M121 Verdict:** **CLOSED** (raw-pointer limitations and Windows TSan/cross-OS blockers explicitly documented)

## 1. Summary of Changes & Coverage

- **Files Changed:** `stdlib/memory.ydv` (`gen_table`/`gen_seq` epoch + `ProvPtr` API), `stdlib/automem.ydv` (`_am_lock`/`_am_unlock` on `am_write_u64`, `am_read_u64`, `am_link`, `am_unlink`, `am_gc_collect`), `compiler/qyn_native.ydv` (`_ir_be_emit_off_guard` in `--mem-debug`), plus 5 new M121 scripts (`scripts/test_m121_*.ps1`, `scripts/bench_m121_overhead.ps1`), 9 `docs/M121_*.md` reports, and `docs/PROGRESS_LEDGER.md`.
- **Raw Pointer & Provenance Coverage:** All 18 M121-B detection cases + 3 `--mem-debug` traps (`PS_01..04` `4/4 PASS`) and `ProvPtr` propagation across locals, calls, returns, offsets, records, and arrays (`PROV_01..02` `2/2 PASS`) verified. Arbitrary raw `pe_get_byte(valid_ptr, oob)` without `MemTracker`/`ProvPtr`/`SafeBuffer` remains undetected.
- **Concurrency & Lifetime Coverage:** `CONC_01..03` (`3/3 PASS`) and `LIFE_01..02` (`2/2 PASS`) passed with `0` deadlocks/leaks. Windows TSan is unavailable (`BLOCKED`).
- **Performance (`bench_m121_overhead.ps1`, 5 runs):** `A_Normal` `83.81 ms` (`3,584 B`) vs `B_MemDebug` `82.31 ms` (`4,608 B`) vs `C_ProvPtr_Checked` `553.83 ms` (`207.6 MB` peak WS for 50k `VirtualAlloc`-backed `ProvPtr` offsets).
- **Historical Regression & Bootstrap:** `11/11` historical suites passed (`HIST_SUITES_FAILED=0`), and 3-stage bootstrap achieved `Stage1==Stage2==Stage3=True`.
