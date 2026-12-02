# QADAV (.ydv) — M92 NEXT MILESTONE RECOMMENDATION

1. **In-Place Arena `tensor_matmul` (`matmul_into`):** Eliminate per-call `VirtualAlloc` overhead in `stub_matmul` (currently `515 ms` vs `15 ms` scalar loop on `100k` `2x2` calls) by supporting arena-backed or pre-allocated destination tensors.
2. **SHA3-256 Upgrade for CB-SRCPP / AGKE / PCC:** Wire `internal/qadav_native/sha3.ydv` (FIPS-202 SHA3-256) into the native patent stubs to replace 63-bit FNV-1a commitments with collision-resistant cryptographic digests.
3. **Real ELF64 / Mach-O64 Codegen or Explicit Scope Scoping:** Either implement `.text` emission in `elf_emitter.ydv` / `macho_emitter.ydv` or mark them explicitly as experimental header prototypes.
4. **Compiler Token-Table Expansion:** Raise the `~32,768`-token ceiling in `compiler/qyn_native.ydv` so future compiler features have ample headroom.
