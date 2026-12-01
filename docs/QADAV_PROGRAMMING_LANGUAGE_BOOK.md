# The Qadav (.ydv) Programming Language Book — M88-P17

> **Honest Status Convention:** Every feature in this book is labeled with its actual verified status in `bin/qyn_native.exe` (`Stage3 == Stage4`, `CF512D61...`): **Implemented**, **Experimental**, **Partially implemented**, or **Not implemented**.

## Chapter 1: Introduction to Qadav
Qadav (`.ydv`) is an independent, statically typed, systems- and AI-native programming language targeting Win64 PE32+ executables and DLLs directly via its self-hosted compiler [qyn_native.ydv](file:///C:/Users/avnis/Downloads/Qadav/compiler/qyn_native.ydv).

## Chapter 2: Installation and Environment
- **Compiler:** `.\bin\qyn_native.exe` (standalone Win64 binary, zero C/Python/LLVM runtime required).
- **Commands:** `<src.ydv> -o <out.exe>`, `<src.ydv> --dll -o <out.dll>`, `<src.ydv> --check`, `<src.ydv> --budget -o <out.exe>`, `-I <dir>`. *(Implemented)*

## Chapter 3: First `.ydv` Program
```ydv
process main⦅⦆ → int64 ⟦
    emit "Hello Qadav\n" ·
    yield 0 ·
⟧
```
*(Implemented — see [p17_hello_calc.ydv](file:///C:/Users/avnis/Downloads/Qadav/examples/p17/p17_hello_calc.ydv))*

## Chapter 4: Syntax and Operators
- **Dual Notation:** `⦅...⦆`/`(...)`, `⟦...⟧`/`{...}`, `↦` (bind), `←` (assign), `⊕`/`+`, `⊖`/`-`, `⊗`/`*`, `⊘`/`/`, `≡`/`==`, `≠`/`!=`, `≺`/`<`, `≻`/`>`, `≼`/`<=`, `≽`/`>=`.
- **Right Shift (`>>`):** Emits logical unsigned shift (`shr rax, cl`) in `qyn_native.ydv`. *(Implemented; arithmetic signed `sar` is in the emitter but not yet bound to a separate operator)*

## Chapter 5: Variables and Constants
- Mutable binding: `int64 x ↦ 10 · x ← 20 ·` *(Implemented)*
- Immutable binding: `const int64 k ↦ 42 ·` — reassignment fails at compile time (`code=17`). *(Implemented)*

## Chapter 6: Types and Type System
- Scalars: `int64`, `float64`, `text`, `logic` (`affirm`/`deny`), `tensor` (type-id). *(Implemented; full tensor shape checking is Partially implemented)*
- Generics: `array<T>` including nested `>>` / `>>>` (`array<array<int64>>`). *(Implemented)*

## Chapter 7: Conditions
`when cond ⟦ ... ⟧ otherwise ⟦ ... ⟧` *(Implemented)*

## Chapter 8: Loops
`cycle cond ⟦ ... ⟧` with nested `break` and `continue` (up to depth 16). *(Implemented)*

## Chapter 9: Functions
`process name⦅T a ⸴ U b⦆ → R ⟦ ... yield val · ⟧` with 2-pass forward resolution (`code=5` arity check) and `0..100+` Win64 args. *(Implemented)*

## Chapter 10: Data Structures
`record Name ⟦ field ↦ Type · ⟧` with `record_init Name ⟦ ... ⟧` and `variant` / `match` with `⟹`. *(Implemented)*

## Chapter 11: Memory and Ownership
- `move x` transfers ownership; subsequent use fails (`code=16`). *(Implemented)*
- Array/string bounds checks trap to `ExitProcess(99)`. *(Implemented)*
- Full cross-function borrow/lifetime region checker: *(Not implemented)*

## Chapter 12: Error Handling
Compile-time diagnostics report `(code=N) at line L, col C`; runtime functions use explicit integer return codes (`0` = ok, negative = error). *(Implemented; exceptions/Result sugar Not implemented)*

## Chapter 13: Modules and Imports
`import <name>` resolves across CWD, `stdlib\`, `internal\qadav_native\`, `selfhost\`, `examples\`, entry parent dir, and `-I <dir>` with cycle detection (`code=11`). *(Implemented)*

## Chapter 14: File Handling
Direct Win32 `CreateFileA`, `ReadFile`, `WriteFile`, `CloseHandle` via `KERNEL32.dll` IAT. *(Implemented)*

## Chapter 15: Networking
WinSock2 (`WS2_32.dll`: `WSAStartup`, `socket`, `bind`, `listen`, `accept`, `connect`, `send`, `recv`) and Schannel (`Secur32.dll`) TLS client handshake. *(TCP Implemented; TLS encrypted app-data roundtrip & TLS server Partially implemented)*

## Chapter 16: Concurrency
Hardware atomics (`atomic_add64`), OS threads/processes (`CreateProcessA`, `WaitForSingleObject`), and multi-process TCP cluster coordination with checkpointing and failover. *(Implemented for local multi-process & threads; async/await syntax Not implemented)*

## Chapter 17: Compiler Internals
`compiler/qyn_native.ydv` performs lexing, 2-pass preregistration, single-pass x86-64 PE32+ emission, constant folding, `* 2^k -> shl` strength reduction, and `--budget` stack/loop analysis (`code=18` cap at >240 locals). *(Implemented)*

## Chapter 18: Runtime Architecture
Freestanding Win64 PE32+ image (`0x140000000` base, `.text` 512KB, `.idata` 2KB, `.rdata` 4KB) with `qadav_alloc` heap allocation. *(Implemented)*

## Chapter 19: Native Interoperability
`--dll` + `export process` emits Win64 PE32+ DLLs (`.edata`) callable from Python, Rust, and Go per [QADAV_INTEROP_ARCHITECTURE.md](file:///C:/Users/avnis/Downloads/Qadav/docs/QADAV_INTEROP_ARCHITECTURE.md). *(Implemented for `int64`/buffer pointers; `XMM` float64 ABI Partially implemented)*

## Chapter 20: QNMF and AI Computing
Original bilateral associative / multi-slot recurrent architecture (`D=16/32/64`, QISA slot annealing, `.qnmf` v2 SHA3-256 checkpoints). *(Experimental / Research-active — see [P17_QNMF_RESEARCH_AND_ABLATION.md](file:///C:/Users/avnis/.gemini/antigravity/brain/2a6c2e04-e0c9-45aa-8cbe-28d1d02367b0/P17_QNMF_RESEARCH_AND_ABLATION.md))*

## Chapter 21: Advanced Language Innovations
Compile-time `--budget` resource analyzer (`locals`, `stack_B`, `loop_depth`), `const`/`move` static safety, and quantum-inspired Clifford/Ising/QISA modules. *(Implemented for `--budget`/`const`/`move`; Quantum modules Experimental)*

## Chapter 22: Security and Cryptography
Pure-`.ydv` FIPS-202 SHA3-256 (`sha3.ydv`), constant-time `sha3_ct_compare`, WOTS (`wots.ydv`), and GF(256) Shamir secret sharing (`p15_patent_audit_native.ydv`). *(Implemented; FNV-1a is non-cryptographic integrity only)*

## Chapter 23: Building Practical Projects
See [p15_qadav_kv_cli.ydv](file:///C:/Users/avnis/Downloads/Qadav/examples/p15_qadav_kv_cli.ydv) (KV CLI vault), [p16_qadav_lib.ydv](file:///C:/Users/avnis/Downloads/Qadav/examples/p16_qadav_lib.ydv) (native DLL), and [p17_hello_calc.ydv](file:///C:/Users/avnis/Downloads/Qadav/examples/p17/p17_hello_calc.ydv). *(Implemented)*

## Chapter 24: Advanced Qadav Development
Self-hosting 4-stage bootstrap (`Stage3 == Stage4`), 25-concept patent/research tracking, and continuous regression verification (`test_p11`..`test_p17`). *(Implemented)*
