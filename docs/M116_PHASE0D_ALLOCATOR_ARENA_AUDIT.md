# Qadav M116 Phase 0D — Allocator & Arena Audit (Agent A)

**Owner:** Agent A (Allocator & Arena Lead)  
**Modified Files:** `stdlib/memory_ai.ydv`  
**Read-Only Audited Files:** `stdlib/memory.ydv`  
**Audit Document:** `docs/M116_PHASE0D_ALLOCATOR_ARENA_AUDIT.md`

---

## 1. Defects Found & Fixed in `stdlib/memory_ai.ydv`

All existing function signatures, `ArenaPlan` record layout, and caller compatibility (`stdlib/inference_engine.ydv`, `stdlib/unified_lcm.ydv`, `stdlib/quantum_neutral.ydv`) were preserved.

### 1.1 `mem_align16(int64 nbytes) -> int64`
- **Defects found:**
  1. **Signed integer overflow near `INT64_MAX`:** For `nbytes > 9223372036854775792` (`INT64_MAX - 15`), `rem = nbytes & 15 != 0` and `nbytes + (16 - rem)` overflowed `int64` to `INT64_MIN` (negative).
  2. **Invalid `nbytes <= 0`:** `nbytes == 0` returned `0`, and negative inputs (e.g. `-1`) wrapped to `0` or remained negative (`-16`).
- **Fix:** Added `when nbytes <= 0 || nbytes > 9223372036854775792` guard returning `-1` (`0 - 1`).

### 1.2 `mem_plan_arena_bytes(int64 n_tensors, int64 elems_per_tensor) -> int64`
- **Defects found:**
  1. **Negative / zero inputs:** `n_tensors <= 0` or `elems_per_tensor < 0` were not rejected.
  2. **Element-count overflow:** `(elems_per_tensor + 1) * 8 + 32` overflowed `int64` when `elems_per_tensor > 1152921504606846969`.
  3. **Multiplication overflow:** `n_tensors * per_t` overflowed `int64` when `n_tensors > INT64_MAX / per_t`.
- **Fix:** Added bounds checks for `n_tensors <= 0`, `elems_per_tensor < 0`, `elems_per_tensor > 1152921504606846969`, `per_t <= 0`, and `n_tensors > (9223372036854775807 / per_t)`, returning `-1` on any failure.

### 1.3 `mem_arena_new(int64 total_bytes) -> ArenaPlan`
- **Defects found:**
  1. **`total_bytes <= 0` or `total_bytes + 64` overflow:** Passing `total_bytes <= 0` (including `-1` propagated from `mem_plan_arena_bytes`) could pass `total_bytes + 64 > 0` to `VirtualAlloc` while recording `total_bytes <= 0`; passing `total_bytes > 9223372036854775743` (`INT64_MAX - 64`) overflowed `total_bytes + 64`.
  2. **Silent `VirtualAlloc` failure propagation:** When `VirtualAlloc` returned `0`, `mem_arena_new` returned `base_ptr = 0` with the caller's `total_bytes` intact and `alloc_cnt = 0`, leading to a null-pointer dereference in `mem_arena_alloc_f64`.
- **Fix:** Added `total_bytes <= 0 || total_bytes > 9223372036854775743` and `p == 0` guards; on failure, returns `ArenaPlan { base_ptr: 0, total_bytes: 0, offset: 0, alloc_cnt: -1 }`.

### 1.4 `mem_arena_alloc_f64(ArenaPlan ap, int64 n_elems) -> array<float64>`
- **Defects found:**
  1. **Use-after-free / null-arena dereference:** No check for `ap.base_ptr == 0` or `ap.total_bytes <= 0`. Calling `mem_arena_alloc_f64` after `mem_arena_free` or on a failed `mem_arena_new` wrote to `0 + ap.offset`.
  2. **Integer overflow on `n_elems`:** `n_elems < 0` or `n_elems > 1152921504606846969` caused overflow in `32 + ((n_elems + 1) * 8)`.
  3. **Unchecked arena bounds / `offset + need` overflow:** Never checked `ap.offset + need <= ap.total_bytes`, allowing out-of-bounds writes past the end of the `VirtualAlloc` slab.
- **Fix:** Added guards for `ap.base_ptr == 0 || ap.total_bytes <= 0 || ap.offset < 0`, `n_elems < 0 || n_elems > 1152921504606846969`, `need <= 0`, and `ap.offset > (ap.total_bytes - need)`. Returns `0` without mutating `ap.offset` or `ap.alloc_cnt` on any failure.

### 1.5 `mem_arena_free(ArenaPlan ap) -> int64`
- **Defects found:**
  1. **Silent double-free:** Calling `mem_arena_free` on an already-freed or failed `ArenaPlan` (`base_ptr == 0`) returned `0` (success).
  2. **Stale metadata:** `total_bytes` and `offset` were not cleared on free, leaving stale `offset` for potential UAF.
  3. **Ignored `VirtualFree` return value:** Did not check whether `VirtualFree` succeeded (`!= 0`).
- **Fix:** Returns `-1` if `ap.base_ptr == 0` (double-free / invalid arena); clears `base_ptr`, `total_bytes`, and `offset` to `0` after `VirtualFree`; returns `-2` if `VirtualFree` returns `0`, else `0`.

### 1.6 `_mem_alloc_f64_arr(int64 n) -> array<float64>`
- **Defects found:**
  1. **Overflow / negative `n`:** `n < 0` or `n > 1152921504606846974` overflowed `(n + 1) * 8`.
  2. **Unchecked `VirtualAlloc` failures:** If `hdr == 0`, `pe_set_u64(0, ...)` crashed; if `data == 0`, `hdr` was leaked.
- **Fix:** Added `n < 0 || n > 1152921504606846974` guard, `hdr == 0` check, and `data == 0` check (freeing `hdr` before returning `0`).

---

## 2. Read-Only Audit of `stdlib/memory.ydv` (For Agent C Integration)

`stdlib/memory.ydv` was **not edited** per ownership rules. Findings below are documented for integration:

1. **`mem_alloc_bytes(int64 size_bytes) -> int64` (lines 10–13):**
   - Properly guards `size_bytes <= 0` (returns `0`) and propagates `VirtualAlloc` `0` on failure. No arithmetic overflow.
2. **`mem_free_bytes(int64 ptr) -> int64` (lines 15–18):**
   - Guards `ptr == 0` (returns `-1`).
   - **API inconsistency:** Returns raw Win32 `VirtualFree` `BOOL` (`1` on success, `0` on failure), whereas `region_destroy` and `sbuf_free` return `0` on success and negative error codes (`-3`) on `VirtualFree` failure.
3. **`region_new(int64 cap_bytes) -> QRegion` (lines 54–64):**
   - Guards `cap_bytes <= 0` and `VirtualAlloc` `p == 0` (sets `is_freed = -1`).
   - **Integer overflow (line 58):** `((cap_bytes + 15) / 16) * 16` overflows signed `int64` for `cap_bytes > 9223372036854775792` (`INT64_MAX - 15`). Although `VirtualAlloc` rejects the resulting negative `SIZE_T` on 64-bit Windows (`p == 0`), an explicit `cap_bytes > 9223372036854775792` guard should be added before alignment.
4. **`region_alloc(QRegion r, int64 size_bytes) -> int64` (lines 66–76):**
   - Guards `r.is_freed != 0 || r.base_ptr == 0 || size_bytes <= 0`, and checks `next_off > r.capacity || next_off < r.offset`.
   - **Integer overflow (line 68):** `((size_bytes + 15) / 16) * 16` overflows signed `int64` for `size_bytes > 9223372036854775792`, producing a negative `aligned_sz` (caught incidentally by `next_off < r.offset` when `r.offset >= 0`). Should add explicit `when size_bytes > 9223372036854775792 [ yield 0 ]` before alignment.
5. **`region_reset(QRegion r) -> int64` (lines 78–84):**
   - Guards `r.is_freed != 0` (returns `-1`), resets `offset` and `alloc_count`, increments `reset_count`. Minor: does not also check `r.base_ptr == 0`.
6. **`region_destroy(QRegion r) -> int64` (lines 86–95):**
   - Properly detects double-free (`is_freed == 1` -> `-2`), invalid/failed region (`is_freed != 0 || base_ptr == 0` -> `-1`), `VirtualFree` failure (`-3`), and clears `base_ptr`, `offset`, `is_freed = 1`.
7. **`region_live_bytes(QRegion r) -> int64` (lines 97–100):**
   - Properly returns `0` when `r.is_freed != 0`, else `r.offset`.

---

## 3. Verification

Compiled and ran temporary test `tmp_a_rt.ydv` covering `mem_align16`, `mem_plan_arena_bytes`, `mem_arena_new`, `mem_arena_alloc_f64`, `mem_arena_free`, `_mem_alloc_f64_arr`, and `QRegion` smoke/overflow checks, then removed all `tmp_a_rt*` artifacts.

**Command:**
```powershell
& "C:\Users\avnis\Downloads\Qadav\bin\qyn_native.exe" tmp_a_rt.ydv -I stdlib --ir-backend -o tmp_a_rt.exe
.\tmp_a_rt.exe
```

**Raw Output:**
```text
[IR-BACKEND] fns=34

ALL_MEMORY_AI_TESTS_PASS0
EXIT=0
```
