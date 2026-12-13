# Qadav (.ydv) Authoritative Language Specification — Current (v2.4)

## 1. Lexical Structure & Dual-Notation Identity
Qadav (`.ydv`) is a UTF-8, statically typed, systems- and AI-native programming language targeting freestanding Win64 PE32+ binaries via `bin/qyn_native.exe`.
- **Delimiters:** `⦅...⦆` / `(...)`, `⟦...⟧` / `{...}`, `[...]`, statement terminators `·` / `.` / `;`, separator `⸴` / `,`.
- **Binding & Mutation:** `↦` (declare/initialize), `←` / `=` (assign/mutate), `→` / `->` (return type), `⟹` / `=>` (match arm).
- **Operators & Precedence (lowest to highest):**
  1. Logical OR (`∨`, `||`) — short-circuiting in Unified IR
  2. Logical AND (`∧`, `&&`) — short-circuiting in Unified IR
  3. Equality & Relational (`≡`/`==`, `≠`/`!=`, `≺`/`<`, `≻`/`>`, `≼`/`<=`, `≽`/`>=`)
  4. Bitwise (`|`, `^`, `&`, `<<`, `>>`)
  5. Additive (`⊕`/`+`, `⊖`/`-`)
  6. Multiplicative (`⊗`/`*`, `⊘`/`/`, `%`) — constant-folded and strength-reduced (`* 2^k` → `shl`)
  7. Unary (`-`, `~`) and Postfix (`[...]`, `[a..b]`, `.field`, `(...)`)

## 2. Type System, Conversions & Generics
- **Scalars:** `int64` (64-bit signed two's complement), `float64` (IEEE-754 double), `text` (UTF-8 null-terminated pointer), `logic` (`affirm`/`deny`), `tensor`.
- **Type Conversions:** `int64` promotes to `float64` in mixed arithmetic via `I2F` (`CVTSI2SD`). Implicit narrowing from `float64` to `int64` is disallowed; explicit truncation uses `F2I` (`CVTTSD2SI`).
- **Typed Arrays:** `array<T>` (`int64`, `float64`, `text`, `record`, nested arrays). Untyped `array` infers element type from literal `[e0, ...]` or defaults to `int64`.
- **Composite Types:** `record Name ⟦ field ↦ Type · ... ⟧`, `variant Name ⟦ Case(T, ...) ⟧` with `match expr ⟦ Case(x) ⟹ ... ⟧` (`_` wildcard supported; unknown case raises `code=8`).
- **Generics & Constraints:** `process name<T>(...)`, `record Name<T, ...>`, and `variant Name<T, ...>` with optional `: numeric` or `: comparable` bounds; monomorphized and executed natively in the Unified IR backend (including nested generic records such as `Set<T>` wrapping `Map<T, int64>`, generic local `T x = ...` bindings, and `Option<T>` / `Result<T, E>`; arity mismatch `code=5`, bound violation `code=10`, specialization cap `64`).

## 3. Evaluation Order, Arithmetic & IEEE-754 Semantics
- **Evaluation Order:** Left-to-right for binary operands and function arguments. Logical `&&` and `||` short-circuit left-to-right.
- **Integer Overflow:** `int64` arithmetic (`+`, `-`, `*`) uses 64-bit two's-complement wraparound semantics (`add`/`sub`/`imul`).
- **Floating-Point Semantics:** `float64` follows IEEE-754 double-precision (`ADDSD`/`SUBSD`/`MULSD`/`DIVSD`). Comparisons use `UCOMISD` + `SETNP` so `NaN == NaN` evaluates to `0` and `NaN < x` evaluates to `0`.

## 4. Memory, Ownership, Immutability & Control Flow
- **Immutability (`const`):** `const <Type> name ↦ expr ·` binds an immutable variable; reassignment raises `code=17`.
- **Ownership (`move`):** `move var` transfers ownership and marks `var` as `MOVED`; subsequent reads or double-moves raise `code=16`. Borrow-lock violation raises `code=19`.
- **Scope & Bounds Safety:** Out-of-scope access raises `code=4`. Array indexing emits runtime bounds checks trapping to `ExitProcess(99)`. Stack frames exceeding `1 MiB` fail-stop (`-2`).
- **Control Flow:** `when ... ⟦ ... ⟧ otherwise ⟦ ... ⟧`, `cycle cond ⟦ ... ⟧`, `for i in a..b`, `for x in arr` with nested `break`/`continue`, `static_assert <const_expr>`.

## 5. Module System, FFI, DLLs & Undefined Behavior
- `import <name>` searches CWD, `stdlib\`, `internal\qadav_native\`, `selfhost\`, `examples\`, entry-file directory, and `-I`/`--include` paths with cycle detection (`code=11`).
- **FFI (`declare`) & DLLs:** Unified IR supports 43 Win32 APIs across `KERNEL32.dll` (24 slots), `WS2_32.dll` (10 slots), and `Secur32.dll` (9 slots) (see Section 6), plus native `--dll` PE32+ `.edata` export directory generation (`export process`) and live dynamic invocation via `LoadLibraryA` / `GetProcAddress` / `call_ptr` (including `Crypt32.dll` X.509 certificates and `vulkan-1.dll` Vulkan/SPIR-V GPU compute).
- **Thread Safety (`Send`/`Sync`, `code=25`):** Passing a `mutable` `array<T>` or `record` argument to `CreateThread` fails compilation with `code=25`.
- **Error Handling:** `stdlib/option.ydv` and `stdlib/result.ydv` provide explicit error propagation; compiler diagnostics emit `code=1..32` (`code=26` escaping `QRegion`, `27-32` IR/COFF/PE codegen).
- **Undefined / Implementation-Defined Behavior:** Integer division/modulo by zero is undefined (hardware `#DE` exception). `internal/qadav_native/elf_emitter.ydv` (Linux ELF64) and `internal/qadav_native/macho_emitter.ydv` (macOS Mach-O 64, payload `<= 3456 B`) are minimal freestanding binary container emitters tested structurally via `tests/emit_cross_bins.ydv` and scheduled for target-OS execution in `.github/workflows/ci.yml` (`ubuntu-latest`, `macos-15-intel`); they are not full `.ydv` `--target` compiler backends, and Windows x64 PE32+ is the locally verified compiler target.

## 6. Unified IR Win64 Runtime, Multi-DLL IAT, Optimizer & Builtins
- **Pruned Multi-DLL IAT (up to 43 slots, `0..42`):** Unified IR PE32+ `.idata` supports up to 3 import descriptors (`KERNEL32.dll`, `WS2_32.dll`, `Secur32.dll`) with dead-DLL IAT pruning so minimal executables import only referenced DLLs (e.g., `KERNEL32.dll`-only minimal executables), plus `0x8160` PE32+ ASLR/DEP/HIGH_ENTROPY_VA and `--dll` `.reloc`/`.edata` generation:
  - `KERNEL32.dll` (`0..23`): `ExitProcess`, `GetStdHandle`, `WriteFile`, `VirtualAlloc`, `CreateFileA`, `ReadFile`, `CloseHandle`, `GetFileSize`, `DeleteFileA`, `GetTickCount64`, `Sleep`, `GetCommandLineA`, `VirtualFree`, `CreateProcessA`, `WaitForSingleObject`, `GetExitCodeProcess`, `CreateDirectoryA`, `CreateThread`, `GetExitCodeThread`, `LoadLibraryA`, `GetProcAddress`, `TerminateProcess`, `QueryPerformanceCounter`, `QueryPerformanceFrequency`.
  - `WS2_32.dll` (`24..33`): `WSAStartup`, `WSACleanup`, `socket`, `bind`, `listen`, `accept`, `connect`, `send`, `recv`, `closesocket`.
  - `Secur32.dll` (`34..42`): `AcquireCredentialsHandleA`, `InitializeSecurityContextA`, `AcceptSecurityContext`, `QueryContextAttributesA`, `EncryptMessage`, `DecryptMessage`, `FreeCredentialsHandle`, `DeleteSecurityContext`, `FreeContextBuffer`.
- **Unified IR Optimizer & Codegen (`compiler/qyn_ir.ydv`, `compiler/qyn_regalloc.ydv`):** 12-GPR + 12-XMM linear-scan allocator (`XMM2..XMM13` with callee-saved prologue preservation), `cflg == 8` immediate operand folding, MOV copy-coalescing, 3-address register-direct ALU, `LEA` strength reduction, `SIB8` direct memory operands (`op=39/40`), `ir_opt_inline` & `ir_opt_leaf_save`, loop SROA, `CMP_LT/CMP_EQ + BR_COND` fusion, `LICM`, `BCE`, 4x scalar loop unrolling (`ir_opt_unroll4`), counted integer/float AVX2/FMA reductions (`op=30..37`, gated by OSXSAVE + XGETBV `XCR0[2:1]=11` + CPUID leaf 7 AVX2 check `op=29`), and hardware `ROL64`/`Keccak-f[1600]` intrinsics (`op=38/42`).
- **High-Res Timing & Release SDK (`stdlib/time.ydv`, `tools/qadav_release.ydv`):** `time_now_us()` provides microsecond monotonic timing via `QueryPerformanceCounter`/`QueryPerformanceFrequency`. `qadav_release.exe` stages `dist/qadav-windows-x64/` with a FIPS-202 `SHA3-256` `MANIFEST_SHA3.txt`.
- **Deterministic Diagnostic Exit:** All CLI diagnostic error paths (`--stdin`, `-o`, `--check`) flush stderr and invoke `ExitProcess(rc)` deterministically.
- **Indirect Function-Pointer Calls (`call_ptr`):** `call_ptr(fn_ptr, arg0, ...)` lowers via Unified IR `op=18, flg=4` (`call rax` with Win64 argument staging) and enables live invocation of dynamically loaded DLL exports (`LoadLibraryA` + `GetProcAddress`).
- **Dynamic Arrays & Generic Statements:** `arr_push(arr, val)` lowers to `__rt_arr_push` (`fn_pcs[2043]`) in the Unified IR backend with automatic `2x` capacity growth (`min 16`). Generic function calls (`foo<T>(...)`) are supported in both expression and statement positions.
- **Native CLI & Build Tools:** `qyn_native.exe` supports `--ir-backend` (default), `--dll`, `--link`, `--mem-debug`, `--no-opt`, `--check`, and `-I <dir>`, alongside `qyn_cli.exe`, `qadav_lsp.exe`, `qadav_dbg.exe`, `qpk.exe`, `qadav_build.exe`, and `qadav_boot.exe` in pure `.ydv`.

## 7. AI-Native IR, Tensor Execution & QNMF-v4/v5 (M104–M122)
- **AI-Native IR Opcodes (`compiler/qyn_ir.ydv`, `docs/AI_NATIVE_IR_SPEC.md`):**
  - `25=T_MATMUL` (`PTR, PTR -> PTR`), `26=T_ADD` (`PTR, PTR -> PTR`), `27=T_RELU` (`PTR -> PTR`), `28=T_FUSED_LINEAR_RELU` (`PTR, PTR -> PTR`).
  - `ir_verify` enforces strict operand type/bounds invariants (`rc=2` on invalid non-`PTR` operands).
  - `ir_ai_fuse(IRModule m)` fuses adjacent `T_MATMUL -> T_ADD -> T_RELU` chains into `T_FUSED_LINEAR_RELU` with static cost reduction (`16+4+2=22 -> 18`).
- **AI Execution Runtime (`stdlib/ai_ir.ydv`):**
  - `ai_fused_linear_relu_into` (single-pass fused matmul + bias + ReLU), `ai_quantize_q8` / `ai_q8_matmul_into` (symmetric INT8 quantization), `ai_sparse_matmul_into` (zero-skipping sparse matmul).
- **QNMF-v4 & Native Neural Training (`stdlib/qnmf_v4.ydv`, `stdlib/nn_native.ydv`):**
  - `QNMFv4Engine` provides deterministic `S` orthogonal slot-keyed memory with cosine similarity, multi-task continual retention (`RetA`), unchained false-positive rejection, and compositional multi-step BFS planning with explicit abstention (`-1`).
  - `NativeMLP` provides pure-Qadav forward/backward SGD training, held-out evaluation, and FNV-1a/checksum-verified checkpoint save/load.
- **QNMF-v5 (`stdlib/qnmf_v5.ydv`):** AVX2-accelerated linear-recurrent fast-weight associative state model (`O(N)` sequence complexity vs `O(N^2)` attention in `stdlib/transformer_native.ydv`).
