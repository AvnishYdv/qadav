# M94 Native Backend Validation

**Script:** `scripts/test_m94_native_backend.ps1`  
**Result:** `passed=6 failed=0` (Exit `0`)

## 1. Typed IR Verifier & Optimizer (`compiler/qyn_ir.ydv`)
- Verified `ir_verify` error codes: `0` (valid), `2` (type mismatch), `3` (invalid branch target), `5` (missing terminator), `6` (invalid operand/vreg).
- Fixed signed 32-bit decoding (`ctx_get_i32`) for `-1` sentinel `dst`/`s1`/`s2` operands in `ir_verify` and `ir_optimize` (eliminating `0xC0000409` out-of-bounds read during DCE/copy-prop).
- Verified `ir_optimize` constant folding (`20 + 22 -> 42`) and dead-code elimination (`v3 = 999` eliminated).

## 2. Physical Register Allocator & x86-64 Codegen (`compiler/qyn_regalloc.ydv`)
- Differential test (`K=3` unoptimized with spilling vs `K=5` IR-optimized with `0` spills): both generated standalone PE32+ executables that executed on Windows with `exit=42`, with smaller optimized codegen (`len2 < len1`).
- Unsupported opcode `99` cleanly rejected by `ir_codegen_x64` returning `-1`.
- Independent Python PE32+ inspection verified `Machine=0x8664`, `Magic=0x020B` (PE32+), size `1,536` bytes, and hardware callee-saved GPR prologue `53 56 57 41 54 41 55 55 48 89 e5`.

## 3. Multi-Object COFF `.obj` Emitter & Linker (`compiler/qyn_linker.ydv`)
- Emitted `obj1.obj` (calling `add_vals` via `IMAGE_REL_AMD64_REL32` + `ExitProcess` IAT) and `obj2.obj` (`add_vals` returning `42`).
- Linked `obj1.obj + obj2.obj -> linked.exe` (`lrc=0`); executed `linked.exe` -> `exit=42`.
- Verified error rejection: duplicate symbol `-2`, undefined symbol `-3`, missing/invalid `.obj` `-1`.

## 4. Compiler CLI Flags & Safety
- Verified `--incremental --budget` (`BUDGET` printed, `.qcache` created, `exit=17`), `--incremental` cache hit (`exit=17`), source edit invalidation & rebuild (`exit=29`), and mutable alias enforcement (`code=19`).
