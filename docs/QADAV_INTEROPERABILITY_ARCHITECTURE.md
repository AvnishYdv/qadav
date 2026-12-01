# Qadav Interoperability Architecture (QIC v1.1) — M88-P17

## 1. Architecture Overview
Qadav (`.ydv`) separates **compiler/runtime independence** from **universal ecosystem interoperability**:
- **Core Independence:** `bin/qyn_native.exe` (`Stage3 == Stage4`) compiles `.ydv` directly to Win64 PE32+ `.exe` and `.dll` binaries using only Windows OS DLLs (`KERNEL32.dll`, `WS2_32.dll`, `Secur32.dll`).
- **Interoperability Boundary:** Foreign languages call Qadav via standard Win64 PE32+ DLLs (`--dll` + `export process`) governed by the Qadav Interoperability Contract (QIC).

## 2. Calling Convention & Data Representation
- **Win64 Fastcall ABI:** Integer/pointer arguments `0..3` in `RCX`, `RDX`, `R8`, `R9` (return in `RAX`); `float64` arguments `0..3` in `XMM0..XMM3` (return in `XMM0`) for `export process` DLLs (`qdv_fma_f64(2.5, 4.0, 1.25) == 11.25` verified via Python `ctypes`). Arguments `4+` are passed on the 16-byte-aligned stack.

## 3. Memory Ownership, Safety & Error Handling
- **Caller-Owned Buffers:** Foreign callers retain ownership of passed buffers for the duration of the call.
- **Defensive Validation:** Exported QIC entrypoints validate `ptr == 0` (`-1`), `len < 0` (`-2`), and ABI version (`qdv_abi_version() -> 65536` for v1.0).
- **PE32+ Export Directory:** Lexicographically sorted `AddressOfNames` table in `.rdata` (Data Directory 0) with `DllMain` returning `1`.

## 4. Verified Foreign Callers (P17)
| Language | Mechanism | Status |
|---|---|---|
| Python 3.15 | `ctypes.CDLL` | Verified (`ver=65536`, `add_mul=126`, `dot=10`, `null_err=-1`, `neg_err=-2`) |
| Rust (`rustc -O`) | `LoadLibraryA` + `GetProcAddress` | Verified (`ver=65536`, `add_mul=126`, `dot=10`) |
| Go | `syscall.NewLazyDLL` | Verified (`ver=65536`, `add_mul=126`, `dot=10`) |
| C# (.NET) | `dotnet` (no .NET SDK installed) | Blocked by host SDK |
| C (`clang`) | Scoop LLVM lacks WinSDK `kernel32.lib` | Blocked by host SDK |
| Java (`javac`) | Not installed on host | Not run |
