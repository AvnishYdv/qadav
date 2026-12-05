# M121 — Honest Language & Runtime Scorecard

**Date:** 2026-12-05  
**Note:** Internal engineering scorecard (not an external independent certification).

## Separated Dimension Breakdown

| Dimension | M120 | M121 | Numerator / Denominator | Evidence & Blocked Criteria |
|---|---:|---:|---|---|
| **1. Language Completeness (21-cat)** | `99.35%` | `99.35%` | `20.86 / 21` | Unchanged in M121 (no new syntax) |
| **2. Strict Language Gate (24-crit)** | `97.92%` | `97.92%` | `23.5 / 24` | Cross-OS execution (`0.5`) remains `BLOCKED` |
| **3. Overall 8-Category Ecosystem** | `99.83%` | `99.88%` | `99.88 / 100` (`+0.05%`) | Runtime/Memory Safety strengthened (`MemTracker gen_table`, `ProvPtr`, `am_gc_collect` lock, `--mem-debug` offset/overflow guards) |
| **4. QNMF Research Maturity** | `98.50%` | `98.50%` | `98.50 / 100` | Untouched in M121 |
| **5. Runtime & Memory Safety** | `94.50%` | `96.00%` | `96.00 / 100` (`+1.50%`) | `PS_01..04` (`4/4`, 18 cases + `--mem-debug`); raw unchecked `pe_get_byte(valid_ptr, oob)` remains outside `MemTracker`/`ProvPtr` |
| **6. Pointer Provenance Coverage** | `N/A` | `75.00%` | `3 / 4` criteria | `ProvPtr` preserves provenance across locals, params, returns, offsets, records, arrays (`PROV_01..02`); raw `int64` casts lose provenance (`-1`) |
| **7. Concurrency Verification Coverage** | `N/A` | `80.00%` | `4 / 5` criteria | `CONC_01..03` (`3/3`), `LIFE_01..02` (`2/2`), `am_gc_collect` spinlock; Windows TSan unavailable (`-1`) |
| **8. Cross-Platform & Hardware Gates** | `BLOCKED` | `BLOCKED` | `0 / 4` live exec | Linux ELF64 (`WSL_RC=1`), macOS Mach-O, physical multi-machine, QPU `#20` remain `BLOCKED` |
