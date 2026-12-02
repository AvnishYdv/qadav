# M97 Legacy Emitter Retirement Audit

**Tested Commit:** `28d24c73374c9b93502d6b422f93159f4bf5e231`  

## 1. Origin of the `524,800`-Byte `.text` Ceiling & M97 Resolution
- **Root Cause:** `qyn_emit_pe_128k_headers` in `compiler/qyn_native.ydv` hardcoded a 3-section PE32+ layout with fixed `524,288` B (512 KB) `.text` at file offset `512` (`512 + 524,288 = 524,800`), followed by `.idata` at `524,800` (RVA `528,384`) and `.rdata` at `526,848` (RVA `532,480`), enforced by `when ctx_get_u64(ctx, 56) >= 524800 { yield 15 . }`.
- **M97 Resolution:** Lifted the legacy PE `.text` ceiling to `1,048,576` B (1 MB, cap `1,049,088`, total PE `1,055,232` B), providing 512 KB of `.text` headroom for self-compilation while keeping all `.text` RVAs and `ctx+526848` symbol offsets intact.

## 2. Features Migrated to Unified IR vs. Remaining Legacy Dependencies
- **Migrated in M97:** String literals (`text`), `emit`/`say`, `array<T>` (`VirtualAlloc`, `arr_len`, indexing, mutation, bounds trap), `record` & field access (`record_init`, `p.f`, `p.f=v`).
- **Still Dependent on Legacy Emitter (Unsafe to Retire Yet):**
  1. `variant` / `match` (pattern matching & exhaustiveness).
  2. Generic functions/records/variants (`<T>` monomorphization).
  3. `for ... in ...` / `for i in a..b` loops.
  4. `float64` & `tensor<float64>[R,C]` / `@gpu`.
  5. `declare` external FFI / WinSock / Schannel / `--dll` `.edata` exports.
  6. Patent keywords (`agke_*`, `pcc_*`, `ethical_boundary`, `reasoning_chain`, `corrupt_pcc`).
- **Completion Criteria for Full Retirement (M98+):** Lower `variant`/`match`, generics, `for-in`, `float64`/`tensor`, `declare`/FFI, `--dll`, and patent constructs in `qyn_ir_backend_compile_to_pe`, and compile `qyn_native.ydv` itself through the Unified IR -> COFF -> PE32+ linker.
