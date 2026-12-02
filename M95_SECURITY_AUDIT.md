# M95 Security, Correctness & Failure Handling Audit

| Audit Area | Implementation & Safeguard | Verification | Status |
|---|---|---|---|
| **Buffer Bounds (COFF/PE)** | `coff_link_objects_raw` validates `fsz < 60 \|\| fsz > 2097152`, `nsec` (`1..16`), `sraw + ssz <= fsz`, `soff + 18 <= fsz`, `patch_off + 4 <= text_cur`, `patch_off + 8 <= text_cur` | Returns `-1` on malformed/truncated `.obj` (`test_m94`, `test_m95`) | Implemented & Tested |
| **Malformed IR** | `ir_verify` checks opcode `0..21`, block bounds, reachability, terminators, vreg bounds, and type matching | Returns `1..6` (`code=23` in `qyn_native.ydv`); `ir_codegen_x64_fn` returns `-1` on invalid opcodes | Implemented & Tested |
| **Signed Sentinel Decoding** | `ir_get_i32` sign-extends `>= 2^31` so `-1` (`0xFFFFFFFF`) never indexes `4294967295 * 4` | `test_m94` & `test_m95` pass without OOB/fastfail | Implemented & Tested |
| **Division by Zero** | `DIV`/`MOD` (`6, 7`) emit `cqo; idiv rcx`; `ir_optimize` guards `v2 != 0` before folding | `10 / 0` traps cleanly with `0xC0000094` (`-1073741676`) in `test_m95` | Implemented & Tested |
| **Symbol & Reloc Integrity** | Duplicate defined symbols rejected (`-2`); undefined symbols rejected (`-3`); unsupported reloc types rejected (`-4`) | Verified in `test_m94` & `test_m95` | Implemented & Tested |
| **Stack Alignment & ABI** | `sub rsp, 520` (`56 + 520 = 576 = 36 * 16`) maintains 16-byte Win64 stack alignment at `CALL`; callee-saved GPRs restored in epilogue | Verified via 6-arg `sum6` + recursive `fib(7)` (`exit=70`) | Implemented & Tested |
| **Borrow & Stack Safety** | Mutable alias / borrow-lock (`code=19`), stack-frame cap (`code=18`) enforced in frontend before codegen | Verified in `test_m94`, `test_m88`, `test_p17` | Implemented & Tested |
