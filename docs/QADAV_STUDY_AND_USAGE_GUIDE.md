# Qadav (`.ydv`) — Complete Study & Usage Guide

**Language Identity:** Qadav (`.ydv`) — A self-hosted, zero-libc, security-first, AI-native systems programming language compiling directly to standalone Windows x64 PE32+ binaries via its Unified IR backend (`--ir-backend`).

---

## 1. Quick Start: How to Compile & Run Qadav

```powershell
# Compile a Qadav program to a standalone native executable
.\bin\qyn_native.exe my_app.ydv -I stdlib --ir-backend -o my_app.exe
.\my_app.exe

# Compile with native memory-safety diagnostic guards (--mem-debug)
.\bin\qyn_native.exe my_app.ydv -I stdlib --ir-backend --mem-debug -o my_app_dbg.exe

# Run the pure-Qadav native verification & benchmark suite
.\bin\qyn_native.exe tests\qadav_native_suite.ydv -I stdlib --ir-backend -o bin\qadav_test_suite.exe
.\bin\qadav_test_suite.exe
```

### Included Native Toolchain (`bin/`)
- `qyn_native.exe` — Self-hosted Qadav compiler (`compiler/qyn_native.ydv` -> Unified IR -> `qyn_regalloc.ydv` -> PE32+ / COFF `qyn_linker.ydv`).
- `qyn_cli.exe` — Project CLI (`doctor`, `check`, `build`, `run`).
- `qadav_lsp.exe` — JSON-RPC 2.0 Language Server.
- `qadav_dbg.exe` — Native debugger with `.qdbg` source maps and trap diagnostics.
- `qpk.exe` — Offline package manager (`init`, `lock`, `verify`).

---

## 2. Core Language Syntax & Type System

Qadav supports both **ASCII syntax** and **symbolic Qadav operators** (`↦` / `=`, `←` / `=`, `⊕` / `+`, `⊖` / `-`, `⊗` / `*`, `⊘` / `/`, `≡` / `==`, `≠` / `!=`, `≺` / `<`, `≻` / `>`, `⟦ ... ⟧` / `{ ... }`, `⦅ ... ⦆` / `( ... )`, `·` / `;`).

```ydv
import option;
import result;

record Pair<A, B> {
    first = A;
    second = B;
}

process safe_div(int64 a, int64 b) -> Result<int64, int64> {
    when b == 0 {
        yield variant_init Result<int64, int64>(Err = 1);
    }
    yield variant_init Result<int64, int64>(Ok = a / b);
}

process main() -> int64 {
    Result<int64, int64> res = safe_div(84, 2);
    match res {
        | Ok(v) => emit v;
        | Err(e) => emit e;
    }
    yield 0;
}
```

### Key Language Features
- **Primitives:** `int64`, `float64`, `logic` (boolean `0`/`1`), `text`, `ptr<T>`, `array<T>` (bounds-checked at runtime, trapping with exit code `99`).
- **Generics:** `record Box<T>`, `variant Option<T>`, `Result<T, E>`, nested `Box<Box<Box<int64>>>` (`>>` / `>>>` supported), and generic `process fn<T>(...)` monomorphized on demand in Unified IR.
- **Control Flow:** `when ... { ... } otherwise { ... }`, `cycle cond { ... }`, `for item in col { ... }`, exhaustive `match` (braced and unbraced single-statement arms).
- **Compile-Time Safety:** Undeclared identifier (`rc=4`), arity mismatch (`rc=5`), type mismatch (`rc=10`), const reassignment (`rc=17`), mutable borrow conflict (`rc=19`), use-after-move (`rc=16`), non-exhaustive `match` (`rc=22`), unreachable arm (`rc=21`).

---

## 3. Memory Safety & Concurrency (`stdlib/memory.ydv`, `automem.ydv`, `concurrency.ydv`)

1. **`QRegion` (16-Byte Aligned Arena):** `region_new(cap)`, `region_alloc(r, sz)`, `region_reset(r)`, `region_destroy(r)`.
2. **`SafeBuffer` (Ownership + Bounds + Tail Canary):** `sbuf_new(cap)`, `sbuf_get_byte`, `sbuf_set_byte`, `sbuf_transfer`, `sbuf_free` (returns `-4` on tail canary corruption, `-2` on double-free).
3. **`MemTracker` + `ProvPtr` (Zero-Alloc Checked Access & Provenance):**
   - `mem_tracker_new(max_slots)` + `mem_alloc_prov(t, size, align)` creates a provenance-tracked `ProvPtr` with `gen_table` epoch and `16B` front/tail redzones.
   - `mem_get_byte_at`, `mem_set_byte_at`, `mem_read_u64_at`, `mem_write_u64_at` validate bounds (`-6`), UAF (`-3`), stale generation after slot reuse (`-7`), and metadata tag (`-4`) with zero `VirtualAlloc` per access.
4. **`AutoHeap` (Thread-Safe Refcounted + Cyclic Mark-Sweep GC):**
   - `am_heap_new`, `am_alloc`, `am_retain`, `am_release`, `am_link`, `am_gc_collect` (protected by `atomic_cas64` spinlock `_am_lock`/`_am_unlock`).
5. **`--mem-debug` Compiler Flag:**
   - Emits inline IR guards (`ptr < 1`, `off < 0`, `ptr + off < ptr` -> exit code `99`) on `pe_get_byte`, `pe_set_*`, and `qadav_alloc` with zero overhead in normal builds.
6. **Hardware Concurrency:** `CreateThread`, `WaitForSingleObject`, `atomic_add64` (`LOCK XADD`), `atomic_cas64` (`LOCK CMPXCHG`), `chan_create`/`chan_send`/`chan_recv`/`chan_destroy`.

---

## 4. Native AI, QNMF-v5 & Defensive Patents

- **`stdlib/qnmf_v5.ydv`:** $O(N d^2)$ causal associative fast-weight recurrence with CPUID-gated 256-bit YMM AVX2 acceleration (`avx2_dot4_f64`) and 2-pass analytical BPTT.
- **`stdlib/avx2_ai.ydv`:** Runtime CPUID-gated 256-bit AVX2 vector kernels (`ai_dot_avx2_f64`).
- **`stdlib/patents_ext.ydv` & `docs/PATENT_IMPLEMENTATION_MATRIX.md`:** All 25 defensive patents implemented and executable in pure Qadav (`QEMWV`, `QECMT`, `QECMA`, `QEC-QEMP`, `QESI`, `CDAGA`, `BARAT`, `SEA`, `EEA`, `AAD`, etc.).

---

## 5. Self-Hosting Bootstrap (Pure Qadav, Zero PowerShell)

```cmd
bootstrap\stage0\qyn_stage0_seed.exe tools\qadav_boot.ydv -I internal\qadav_native --ir-backend -o bin\qadav_boot.exe
bin\qadav_boot.exe
bin\qyn_native.exe tests\qadav_ci_runner.ydv --ir-backend -o bin\qadav_ci_runner.exe
bin\qadav_ci_runner.exe
```
