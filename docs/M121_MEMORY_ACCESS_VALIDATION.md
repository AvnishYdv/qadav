# M121-B — Memory Access Validation Report

**Date:** 2026-12-05  
**Suite:** [test_m121_pointer_safety.ps1](file:///c:/Users/avnis/Downloads/Qadav/scripts/test_m121_pointer_safety.ps1) (`4/4 PASS`, covering all 18 cases + 3 `--mem-debug` traps)

## 1. Selected Architecture

1. **`MemTracker` + `ProvPtr` Checked Access (`stdlib/memory.ydv`):**
   - Out-of-band 48B slot table + parallel 8B `gen_table` (`mem_tracker_new`, `mem_alloc_tracked`, `mem_alloc_prov`, `mem_ptr_*`, `mem_free_tracked`, `mem_ptr_free`).
   - Validates `magic`, `slot_tag`, `gen == cur_g` (`-7`), `state == 1` (`-3`), `[up, up + sz)` bounds and `int64` overflow (`-6`).
2. **Compiler `--mem-debug` Offset/Overflow Guards (`compiler/qyn_native.ydv`):**
   - `_ir_be_emit_off_guard` traps `ptr < 1`, `off < 0`, and `ptr + off < ptr` (`rc=99`) on `pe_get_byte` and `pe_set_*`.

## 2. Verification Table (All 18 Cases + `--mem-debug`)

| ID | Case | Type | Input | Expected | Actual | Code / Trap | Detector | FP/FN |
|---|---|---|---|---|---|---|---|---|
| 1 | Valid in-bounds write | `ProvPtr` | `p, off=0, val=42` | `0` | `0` | `0` | `MemTracker` | None |
| 2 | Valid in-bounds read | `ProvPtr` | `p, off=0` | `42` | `42` | `42` | `MemTracker` | None |
| 3 | 1-byte OOB read | `ProvPtr` | `p + 16` | `-6` | `-6` | `-6` | `MemTracker` | None |
| 4 | 1-byte OOB write | `ProvPtr` | `p + 16, val=99` | `-6` | `-6` | `-6` | `MemTracker` | None |
| 5 | Large positive offset | `ProvPtr` | `p + 1000000` | `-6` | `-6` | `-6` | `MemTracker` | None |
| 6 | Negative offset | `ProvPtr` | `p - 1` | `-6` | `-6` | `-6` | `MemTracker` | None |
| 7 | Offset int64 overflow | `ProvPtr` | `p + 9223372036854775800` | `-1` | `-1` | `-1` | `mem_ptr_offset` | None |
| 8 | Interior ptr R/W & boundary span | `ProvPtr` | `p+8` (OK), `p+12` u64 (OOB) | `777`, `-6` | `777`, `-6` | `0`, `-6` | `MemTracker` | None |
| 9 | Access after free (UAF) | `ProvPtr` | `p` after `mem_ptr_free` | `-3` | `-3` | `-3` | `MemTracker` | None |
| 10 | Double free | `ProvPtr` | `mem_ptr_free(t, p)` x2 | `-2` | `-2` | `-2` | `MemTracker` | None |
| 11 | Invalid free | `MemTracker` | `123456` | `-1` | `-1` | `-1` | `MemTracker` | None |
| 12 | Free interior pointer | `ProvPtr` | `mem_ptr_free(t, p+8)` | `-1` | `-1` | `-1` | `mem_ptr_free` | None |
| 13 | Stale pointer after slot reuse | `ProvPtr` | `first` after slot 0 reused | `-7` | `-7` | `-7` | `gen_table` | None |
| 14 | Redzone corruption | `MemTracker` | `pe_set_byte(rz, 16, 88)` | `-5` | `-5` | `-5` | Redzone canary | None |
| 15 | Metadata corruption | `MemTracker` | Tampered `+40` tag | `-4` | `-4` | `-4` | `_mt_tag` | None |
| 16 | Zero-size allocation | `MemTracker` | `size=0` | `0` | `0` | `0` | `mem_alloc_tracked` | None |
| 17 | Allocation-size overflow | `MemTracker` | `size=9223372036854775800` | `0` | `0` | `0` | `mem_alloc_tracked` | None |
| 18 | Alignment violations | `MemTracker` | `align=12, 4` | `0` | `0` | `0` | `mem_alloc_tracked` | None |
| 19 | `--mem-debug` neg offset | `pe_get_byte` | `pe_get_byte(p, -1)` | Trap | Trap | `rc=99` | Compiler IR | None |
| 20 | `--mem-debug` ptr+off overflow | `pe_get_byte` | `pe_get_byte(p, 9223372036854775800)` | Trap | Trap | `rc=99` | Compiler IR | None |
| 21 | `--mem-debug` null store | `pe_set_u64` | `pe_set_u64(0, 0, 123)` | Trap | Trap | `rc=99` | Compiler IR | None |

## 3. Explicit Limitations

- Unchecked raw `pe_get_byte(valid_ptr, oob_off)` (where `valid_ptr > 0` and `off >= 0` without overflow) bypasses `MemTracker`/`SafeBuffer`/`AutoHeap` and is **not** trapped.
