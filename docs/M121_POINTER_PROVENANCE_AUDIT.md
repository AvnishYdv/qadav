# M121-A — Raw Pointer Provenance Audit

**Date:** 2026-12-05  
**Starting Commit:** `046e337e14d92448eba57ea11c05d52df0dc0965` (`main`)

## 1. Pointer Representation & Lowering in Qadav

- **Type & IR Representation:** In `compiler/qyn_native.ydv` and `compiler/qyn_regalloc.ydv`, pointers (`ptr<T>`, `text`, `record`, `variant`, `array<T>`) use 64-bit Win64 addresses (`ir_ty = 3`), while raw OS/allocator handles (`VirtualAlloc`, `qadav_alloc`, `mem_alloc_bytes`, `region_alloc`, `mem_alloc_tracked`) are returned and passed as `int64` (`ir_ty = 1`).
- **Arithmetic & ABI:** Pointer arithmetic (`p + off`, `p - off`, `arr[i]`) lowers to 64-bit integer arithmetic in general-purpose registers. Win64 calling convention (`RCX, RDX, R8, R9 -> RAX`) passes 64-bit values with no implicit fat-pointer metadata.
- **Access Primitives:**
  - `arr[ix]`: `--ir-backend` emits inline bounds checks (`ix < 0 || ix >= arr_len -> __rt_bounds_trap`, exit code `99`).
  - `pe_get_byte(ptr, off)` / `pe_set_byte|u16|u32|u64(ptr, off, val)`: normal build emits raw `[ptr + off]` load/store; `--mem-debug` emits `_ir_be_emit_null_guard` (`ptr < 1 -> __rt_bounds_trap`, exit code `99`).
  - `SafeBuffer` / `QRegion` / `AutoHeap` / `MemTracker`: explicit out-of-band metadata records/tables in `stdlib/memory.ydv` and `stdlib/automem.ydv`.

## 2. Pointer-Access Classification Table

| Pointer Category | Baseline (M120) Detection | M121 Target & Limitation |
|---|---|---|
| **MemTracker allocation** | 48B slot (`user_ptr, raw_base, size, align, state, magic_tag`) + 16B front/tail redzones | Upgrade to 64B slot with `gen` epoch; detects OOB, UAF, double/invalid free, redzone/metadata corruption, overflow, alignment |
| **SafeBuffer** | `magic`, `freed`, `0 <= idx < cap`, 16B tail canary (`-4`) | Preserved; explicit API (`sbuf_get_byte`/`sbuf_set_byte`) |
| **QRegion** | Arena capacity, overflow, `is_freed` (`region_alloc`) | Arena boundary enforced on allocation; raw sub-pointers returned by `region_alloc` are unchecked on raw `pe_*` deref |
| **AutoHeap** | 1-based handle, 32B slot table, UAF/OOB/double-free/GC cycle reclamation | Add `_am_lock`/`_am_unlock` to `am_gc_collect`, `am_read_u64`, `am_write_u64`, `am_link`, `am_unlink` |
| **Tracked pointer alias** | Lost if copied into plain `int64` without `MemTracker` lookup | Preserved via `ProvPtr` value-carrying provenance record (`addr, base, size, gen, slot_idx, tracker`) across locals, params, returns, offsets, structs, arrays |
| **Freed tracked pointer** | Detected by `mem_check_access` / `mem_free_tracked` (`-3` / `-2`) | Also catches stale pointers after **slot reuse** via `gen` epoch mismatch (`-7`) |
| **Interior pointer** | `mem_check_access` validates `ptr >= up && ptr + access_bytes <= up + sz`; `mem_free_tracked` rejects interior free (`-1`) | Preserved + `ProvPtr` offset arithmetic (`mem_ptr_offset`) validates offset & bounds |
| **Invalid pointer (null / <= 0)** | `--mem-debug` traps `ptr < 1` (`rc=99`) on `pe_*` and `qadav_alloc` | Extend `--mem-debug` to also trap negative offsets (`off < 0`) and `ptr + off` signed overflow (`rc=99`) |
| **Untracked external pointer** | Not in `MemTracker` | **Explicit limitation:** `pe_get_byte(valid_ext_ptr, oob_off)` cannot detect OOB without allocation metadata |
| **Raw integer-derived pointer** | Arbitrary `int64` cast/arithmetic | **Explicit limitation:** arbitrary `int64` values are not proven safe; `--mem-debug` only traps `ptr < 1`, `off < 0`, or `ptr + off < ptr` |
