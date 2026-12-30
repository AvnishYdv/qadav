# Qadav Compiler & Type System Audit

**Audited Files:** `compiler/qyn_native.ydv`, `compiler/qyn_ir.ydv`, `compiler/qyn_regalloc.ydv`, `compiler/qyn_linker.ydv`

## Verified Compiler & Type-System Capabilities

| Component | Implementation State | Verification Evidence |
|---|---|---|
| **Lexer & Dual-Syntax Parser** | Supports ASCII (`{ } = == != < > + - * /`) and Unicode (`⟦ ⟧ ↦ ← ≡ ≠ ≺ ≻ ⊕ ⊖ ⊗ ⊘`), line `//` and block `/* ... */` comments, UTF-8 BOM guard (`code=100`) | `qadav_100_tests.ydv` (`100/100`), `CI-01`, `test_area_a_compiler_hardening.ydv` (`AREA_A_COMPILER_HARDENING_PASS`) |
| **Type Checker & Inference** | Static typing (`int64`, `float64`, `text`, `logic`, `array<T>`, `record`, `variant`), explicit `to_i64` requirement (forbids silent `float64 -> int64` narrowing -> `code=10`), generics `<T>` with `: numeric` / `: comparable` bounds | `CI-03` (`rc=2,4,5,10,17,19,21,22`), `test_ecosystem_closure_mission6.ydv` (`ADV_02` rc=10), `app06_generics_option_result.ydv` |
| **Ownership, Borrow & Concurrency** | `const` reassignment guard (`code=17`), `move` UAF (`code=16`), alias borrow lock (`code=19`), non-exhaustive/duplicate `match` (`code=21/22`), `QRegion` escape (`code=26`), `Send`/`Sync` thread check (`code=25`) | `qadav_zero_loophole_audit.ydv` (`AUDIT_NEG_COMPILE_PASSED:18`, `STRESS_20X_CODE10_PASS:20`) |
| **Unified IR (`compiler/qyn_ir.ydv`)** | `to_i64` emits clean `MOV(ty=1)` into a new `int64` vreg (fixes `ir_verify` `code=23` on `to_i64(x)==0`), CSE/LICM/BCE/SROA, 4x scalar unroll (`ir_opt_unroll4`), AVX2 integer & float reductions (`op=35/36/37`), hardware `ROL64` (`op=38`), `SIB8` (`op=39/40`), `keccak_f1600_hw` (`op=42`), fused `T_FUSED_LINEAR_RELU` | `test_div_pow2.ydv` (`CMP=0 RUN=0`), `CI-09`, `test_area_c_stdlib_hardening.ydv` |
| **Register Allocator & Win64 ABI (`qyn_regalloc.ydv`)** | 12-GPR + 12-XMM linear-scan allocator (`XMM6..XMM15` callee-saved preserved), immediate folding, `>=5` Win64 stack arg staging, `__chkstk` frame probing, direct SIB8 memory operands | `tests/test_area_a_compiler_hardening.ydv`, `CI-09`, `CI-10` |
| **PE32+ Emitter & COFF Linker (`qyn_linker.ydv`)** | Multi-DLL IAT (up to 43 slots across `KERNEL32.dll`, `WS2_32.dll`, `Secur32.dll` with dead-DLL IAT pruning), `--dll` `.edata` exports, `.reloc` ASLR `0x8160` (`HIGH_ENTROPY_VA | DYNAMIC_BASE | NX_COMPAT`), `--link` multi-object COFF linking | Verified live: all tools emit `DLLCHAR=0x8160`; `CI-05` live DLL `call_ptr(19,23)==42`; `stdlib/qadav_dll_exports.ydv --dll` verified |
| **Runtime Bounds & Fault Injection** | Implicit array bounds traps (`ExitProcess(99)`), `--mem-debug` guard pages, `1 MiB` stack overflow fail-stop | `CI-04` (`rc=99`), `qadav_zero_loophole_audit.ydv` (`AUDIT_TRAPS_PASSED:18`) |

## Known Compiler Constraints
- Float literals truncate precision at 15 significant decimal digits (overflow-safe up to +/-300 decimal exponent; scientific notation e.g. `1e-20`, `2.5E+2`, `1e309` supported; `.5`/`1.`/`0x` remain unsupported). See [`QADAV_REMAINING_DEFECTS_AND_RISKS.md`](QADAV_REMAINING_DEFECTS_AND_RISKS.md) for open type-aliasing (`text`/`int64`) and legacy `--check` constraints.
