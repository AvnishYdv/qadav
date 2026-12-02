# M98 Remaining Language Gaps

**Audit Date:** 2026-12-03

## 1. Compiler & Backend Gaps (Highest Priority for M99+)
1. **`variant` & `match` in Unified IR:** Tagged union allocation, tag dispatch, and exhaustiveness checks (`code=21/22`) remain legacy-emitter-only.
2. **Generics `<T>` in Unified IR:** Monomorphization of generic functions, `record<T>`, and `variant<T>` is required before `stdlib/vec.ydv`, `map.ydv`, `option.ydv`, `result.ydv` can run on Unified IR.
3. **`float64` & `tensor` in Unified IR:** XMM register allocation (`xmm0..xmm7`) in `compiler/qyn_regalloc.ydv` and SSE2/AVX2 instruction emission are needed for `math.ydv`, `linear_algebra.ydv`, `statistics.ydv`, and QNMF.
4. **`declare` FFI & `--dll` `.edata` in Unified IR / Linker:** General DLL import resolution in `qyn_linker.ydv` (beyond the 4 kernel32 imports) and `.edata` export generation.
5. **Self-Compilation via Unified IR:** Once items 1–4 are closed, compile `compiler/qyn_native.ydv` itself through Unified IR → COFF → PE32+ and retire `--legacy-emitter`.

## 2. Standard Library & Ecosystem Gaps
1. **Networking & Protocols:** Schannel TLS encrypted app-data roundtrip, TLS server mode, HTTP/1.1 client/server, and JSON/CSV parsers are missing from `stdlib/`.
2. **Unified `stdlib/crypto.ydv`:** Crypto primitives (`sha3`, `hmac`, `wots`, `merkle`) reside in `internal/qadav_native/` rather than a clean `stdlib/crypto.ydv` facade.
3. **Developer Tooling:** `internal/qadav_native/lsp.ydv` is a prototype not wired into `ide/vscode-qadav`; no source-level PDB/DWARF debugger or stack-trace symbolizer exists.
4. **Cross-Platform Targets:** `elf_emitter.ydv` (Linux) and `macho_emitter.ydv` (macOS) remain stubs; production support is Windows x64 PE32+ only.
5. **Runtime Memory:** Heap allocations from `array<T>` and `record_init` use `VirtualAlloc` without automatic scope/arena reclamation or garbage collection.
