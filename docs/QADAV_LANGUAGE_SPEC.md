# Qadav (.ydv) Authoritative Language Specification — M88-P16 (v2.0)

## 1. Lexical Structure & Dual-Notation Identity
Qadav (`.ydv`) is a UTF-8, statically typed, systems- and AI-native programming language targeting freestanding Win64 PE32+ binaries via `bin/qyn_native.exe`.
- **Delimiters:** `⦅...⦆` / `(...)`, `⟦...⟧` / `{...}`, `[...]`, statement terminators `·` / `.` / `;`, separator `⸴` / `,`.
- **Binding & Mutation:** `↦` (declare/initialize), `←` / `=` (assign/mutate), `→` / `->` (return type), `⇒` / `=>` (match arm).
- **Operators & Precedence (lowest to highest):**
  1. Logical OR (`∨`, `||`), Logical AND (`∧`, `&&`)
  2. Equality & Relational (`≡`/`==`, `≠`/`!=`, `≺`/`<`, `≻`/`>`, `≼`/`<=`, `≽`/`>=`)
  3. Bitwise (`|`, `^`, `&`, `<<`, `>>`)
  4. Additive (`⊕`/`+`, `⊖`/`-`)
  5. Multiplicative (`⊗`/`*`, `⊘`/`/`) — constant-folded and strength-reduced (`* 2^k` → `shl rax, k`)
  6. Unary (`-`, `~`) and Postfix (`[...]`, `[a..b]`, `.field`, `(...)`)

## 2. Type System & Generics
- **Scalars:** `int64` (64-bit signed), `float64` (IEEE-754 double), `text` (UTF-8 null-terminated pointer), `logic` (`affirm`/`deny`), `tensor`.
- **Typed Arrays:** `array<T>` (e.g. `array<int64>`, `array<float64>`, `array<text>`, `array<Pt>`, nested `array<array<int64>>` and `array<array<array<int64>>>`). Untyped `array` infers element type from array literal `[e0, ...]` or defaults to `int64`.
- **Composite Types:** `record Name ⟦ field ↦ Type · ... ⟧`, `variant Name ⟦ Case(T, ...) ⟧` with `match expr ⟦ Case(x) ⟹ ... ⟧`.

## 3. Functions, Forward Calls & Win64 ABI
- Two-pass signature pre-registration (`qyn_preregister_fns`) resolves forward `process` return types and enforces arity (`code=5`).
- Native Win64 CallN marshalling supports `0..100+` arguments with 16-byte stack alignment.

## 4. Memory, Ownership, Immutability & Control Flow
- **Immutability (`const`):** `const <Type> name ↦ expr ·` binds an immutable variable; any subsequent reassignment (`name ← ...`) is rejected at compile time (`code=17`).
- **Ownership (`move`):** `move var` transfers ownership and marks `var` as `MOVED`; subsequent reads or double-moves fail at compile time (`code=16`).
- **Scope Safety:** Out-of-scope variable access fails at compile time (`code=4`).
- **Bounds Safety:** Array and string indexing emit runtime bounds checks trapping to `ExitProcess(99)`.
- **Control Flow:** `when ... ⟦ ... ⟧ otherwise ⟦ ... ⟧`, `cycle cond ⟦ ... ⟧` with nested `break` and `continue`, `static_assert <const_expr>`.

## 5. Module System, DLL Exports & Native Runtime ABI
- `import <name>` searches CWD, `stdlib\`, `internal\qadav_native\`, `selfhost\`, `examples\`, entry-file parent directory, and `-I <dir>` / `--include <dir>` paths with cycle detection (`code=11`).
- **Shared-Library Compilation (`--dll` & `export process`):** `bin/qyn_native.exe <src.ydv> --dll -o <out.dll>` emits a Win64 PE32+ DLL (`IMAGE_FILE_DLL`), a `DllMain` entrypoint returning `1`, and a lexicographically sorted PE32+ `.edata` Export Directory in `.rdata` for every `export process` symbol, conforming to [QADAV_INTEROP_CONTRACT.md](file:///C:/Users/avnis/Downloads/Qadav/docs/QADAV_INTEROP_CONTRACT.md).
- Native PE32+ `.idata` imports `KERNEL32.dll` (30), `WS2_32.dll` (10), and `Secur32.dll` (8 Schannel TLS).
