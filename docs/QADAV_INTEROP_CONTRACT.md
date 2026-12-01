# Qadav Interoperability Contract (QIC v1.0) — M88-P16

## 1. Purpose & Independence Principle
The **Qadav Interoperability Contract (QIC)** defines the stable binary and protocol boundary between Qadav (`.ydv`) and external programming languages (C, C++, Rust, Go, Python, C#, Node.js/JS).
- **Independence:** Qadav's compiler (`bin/qyn_native.exe`), runtime, standard library, and QNMF AI engine are implemented in pure `.ydv` with zero dependency on external language toolchains.
- **Bidirectional Interop:** Qadav compiles native Win64 PE32+ DLLs (`--dll` + `export process`) that foreign languages load directly via `LoadLibraryA` / `GetProcAddress` / `ctypes` / `syscall.NewLazyDLL` / `[DllImport]`.

## 2. Calling Convention & ABI
- **Target ABI:** Microsoft x64 (`Win64` fastcall):
  - First 4 integer/pointer arguments in `RCX`, `RDX`, `R8`, `R9`; additional arguments on the 16-byte-aligned stack (`[RSP+32+...]`).
  - Integer/pointer return value in `RAX`.
  - Caller-allocated 32-byte shadow space; callee preserves `RBX`, `RBP`, `RDI`, `RSI`, `R12-R15`.
- **DLL Entrypoint (`DllMain`):** Emitted automatically by `bin/qyn_native.exe --dll` returning `1` (`TRUE`).
- **Export Directory (`.edata`):** Lexicographically sorted `AddressOfNames` table in `.rdata` (Data Directory 0) enabling standard Windows `GetProcAddress` binary search.

## 3. Primitive & Buffer Type Mapping
| Qadav Type | Width | C / C++ | Rust | Go | Python (`ctypes`) | C# (`DllImport`) |
|---|---|---|---|---|---|---|
| `int64` | 64-bit signed | `int64_t` | `i64` | `int64` | `c_int64` | `long` (`Int64`) |
| `float64` | 64-bit IEEE-754 | `double` | `f64` | `float64` | `c_double` | `double` |
| `text` / `int64` ptr | 64-bit ptr | `const uint8_t*` | `*const u8` | `uintptr` | `c_void_p` / `c_char_p` | `IntPtr` |
| `logic` | 64-bit (`0`/`1`) | `int64_t` | `i64` | `uintptr` | `c_int64` | `long` |

## 4. Ownership, Bounds & Error Propagation
- **Caller-Owned Buffers:** Foreign callers passing buffers (`ptr`, `len`) retain ownership and must keep memory pinned/valid for the duration of the Qadav call.
- **Null/Invalid Arguments:** Exported Qadav functions validate `ptr == 0` or `len < 0` and return explicit negative error codes (`-1` null pointer, `-2` invalid length, `-3` version mismatch) without crashing the host process.
- **ABI Version Negotiation:** Exported QIC libraries expose `qdv_abi_version() -> int64` returning `(major << 16) | minor` (`0x00010000` = `65536` for QIC v1.0).
