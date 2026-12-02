# M98 Language Backend Parity Report

**Audit Date:** 2026-12-03  
**Compiler:** `bin/qyn_native.exe` (`SHA256 = 2A9F4DEB8F8B1CE176BE40EF4E508BB1B805A7E50694474F7EE07CEBDEE5C543`, `1,055,232` bytes)

## 1. Unified IR Backend vs Legacy Emitter Parity Matrix

| Feature / Construct | Legacy Emitter (`--legacy-emitter`) | Unified IR Backend (Default) | M98 Status | Verification |
|---|---|---|---|---|
| `process`, `int64`, `yield` | Yes | Yes | **PARITY** | `test_m95`, `test_m96` |
| Arithmetic (`+`, `-`, `*`, `/`) | Yes | Yes | **PARITY** | `test_m94`..`test_m97` |
| Bitwise (`&`, `\|`, `^`, `<<`, `>>`) | Yes | Yes | **PARITY** | `test_m96` |
| Comparisons (`==`, `!=`, `<`, `>`, `<=`, `>=`) | Yes | Yes | **PARITY** | `test_m96` |
| `when`/`otherwise`, `cycle`, `break`, `continue` | Yes | Yes | **PARITY** | `test_m96` |
| 6-arg Win64 calls & recursion | Yes | Yes | **PARITY** | `test_m95`, `test_m96` |
| String literals (`text`, `.rdata`, escapes) | Yes | Yes | **PARITY (M97)** | `test_m97` TEST 1 (`outMatch=True`) |
| `emit` / `say` (`text` & `int64`) | Yes | Yes | **PARITY (M97)** | `test_m97` TEST 1 (`outMatch=True`) |
| `array<T>`, `arr_len`, `a[i]`, `a[i]=v`, OOB trap `99` | Yes | Yes | **PARITY (M97)** | `test_m97` TEST 2–3 |
| `record`, `record_init`, `p.f`, `p.f=v` | Yes | Yes | **PARITY (M97)** | `test_m97` TEST 4–5 |
| `for i in a..b` & `for x in arr` (+ `break`/`continue`) | Yes | **Yes (NEW M98)** | **PARITY (M98)** | `test_m98_for_in_parity.ps1` (3/3 PASS) |
| `import` / `import as` (non-legacy modules) | Yes | Yes (pre-lexed) | **PARITY** | `qyn_load_mod_dfs` |
| `variant` / `match` | Yes | No (`code=24`) | **LEGACY-ONLY** | `_qyn_is_ir_compatible` (`k==60/62`) |
| Generics `<T>` & constraints | Yes | No (`code=24`) | **LEGACY-ONLY** | `test_m92_language.ps1` |
| `float64` & `tensor<float64>[R,C]` / `@gpu` | Yes | No (`code=24`) | **LEGACY-ONLY** | `test_m91_tensor_matmul.ps1` |
| `declare` FFI & `--dll` (`export process`) | Yes | No (`code=24`) | **LEGACY-ONLY** | `test_p16_ecosystem.ps1` |
| `const`, `move`, borrow-lock enforcement | Yes | Partial | **LEGACY-ONLY** | `test_p13_compiler_safety.ps1` |
| Patent keywords (`agke_*`, `pcc_*`, `recall_*`) | Yes | No (`code=24`) | **LEGACY-ONLY** | `test_m90_agke`, `test_m90_pcc` |

## 2. Summary Counts
- **Unified IR Native Verified Feature Groups:** 12 (up from 11 in M97, +`for-in` range & collection loops in M98).
- **Legacy-Only Feature Groups Remaining:** 6 (`variant`/`match`, generics `<T>`, `float64`/`tensor`, `declare`/`--dll`, `const`/`move`/borrow enforcement, patent domain keywords).
