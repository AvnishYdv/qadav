# Qadav (`.ydv`) — Benchmark & Language Comparison Report

**Date:** 2026-12-05  
**Compiler:** `bin/qyn_native.exe` (`SHA256=012384975A4ABE076480F6AB3E0F70257EC57C652ADBA2ECCE884EA10CF91743`, `1,199,616` bytes, `[IR-BACKEND] fns=252`)  
**Reproducible Native Suite:** [tests/qadav_native_suite.ydv](file:///c:/Users/avnis/Downloads/Qadav/tests/qadav_native_suite.ydv) (`bin/qadav_test_suite.exe`)

---

## 1. Measured Performance: Qadav vs Python 3.15

| Benchmark | Qadav (`--ir-backend`) | Python 3.15 | Speedup |
|---|---:|---:|---:|
| **50M-Iter Integer Compute (`Int50M`)** | `344 ms` (native suite) / `500 ms` (standalone) | `32,101 ms` | **`64.2×` – `93.3×` faster** |
| **20,000 × 1024-dim `float64` AVX2 Dot (`AVX2_20k`)** | `31 ms` (standalone) / `47 ms` (native suite) | `5,360 ms` | **`114.0×` – `172.9×` faster** |
| **50k Checked `ProvPtr` R/W (`mem_set_byte_at`/`mem_get_byte_at`)** | `47 ms`, `2.81 MB` peak WS | N/A | `11.78×` faster & `73.9×` less RAM vs M121 |

---

## 2. Measured AI Architecture: `QNMF-v5` (AVX2) vs `NativeTransformer`

| Sequence Length (`D=32`, 5 iters) | `QNMF-v5` (AVX2, $O(N d^2)$) | `NativeTransformer` ($O(N^2 d)$) | Measured Speedup |
|---|---:|---:|---:|
| `N=64` (15 iters) | `94 ms` | `281 ms` | **`2.99×`** |
| `N=128` (10 iters) | `125 ms` | `375 ms` | **`3.00×`** |
| `N=256` (5 iters) | `125 ms` | `516 ms` | **`4.13×`** |
| `N=512` (5 iters, `qadav_test_suite.exe`) | `218 ms` | `1,797 ms` | **`8.24×`** |
| **Associative Recall (`QNMF-0H`, `N=256`)** | `31 ms` (`98.8%` acc) | `328 ms` | **`10.58×`** (M116 Phase 0H) |

---

## 3. Honest Parameter-by-Parameter Comparison (Qadav vs Python, C, C++, Rust)

| Parameter | Qadav (`.ydv`) | Python 3.15 | C / C++ | Rust |
|---|---|---|---|---|
| **Raw Execution Speed** | Native x64 + AVX2 (`64×–173×` > Python) | Interpreted (slowest) | Fastest scalar loop auto-vectorization (`-O2`/`-O3`) | Fastest scalar loop auto-vectorization (`-O2`/`-O3`) |
| **Binary Independence** | **Zero-libc PE32+**, no external CRT/LLVM needed | Requires Python runtime | Requires libc / MSVC CRT | Requires libc / system linker |
| **Memory Safety** | Bounds-checked arrays (`rc=99`), `MemTracker` redzones, `ProvPtr` `gen` epochs, `AutoHeap` GC, `--mem-debug` | GC + runtime bounds | Manual / unsafe by default (needs ASan) | Compile-time borrow checker (strongest static guarantee) |
| **Native AI / QNMF** | Built-in `QNMF-v5` ($O(N d^2)$), `avx2_ai`, 25 defensive AI patents | External C/CUDA libs (PyTorch) | External libs | External crates |
| **Cross-Platform Maturity** | Windows x64 verified; Linux ELF64 / macOS Mach-O execution `BLOCKED` | Cross-platform | Cross-platform | Cross-platform |

### Where Qadav Excels & Where Work Remains
- **Ahead:** Native zero-libc PE32+ independence, `64×–173×` faster than Python, built-in `QNMF-v5` (`8.24×` at `N=512` and `10.58×` associative recall vs `NativeTransformer`), and built-in 25 defensive AI/cryptographic patents.
- **Honest Gaps:** Mature LLVM/GCC `-O2` C/C++/Rust compilers still have broader scalar loop optimizations (LICM, auto-vectorization), Rust has full static lifetime/borrow inference, and Qadav's Linux ELF64 / macOS Mach-O execution remains blocked without live Linux/macOS hosts.
