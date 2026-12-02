# M95 Register Allocator Verification (`compiler/qyn_regalloc.ydv`)

## 1. Architecture & Fixes Verified in M95
- **Physical GPR Pool (`max_regs = 5`):** `0 -> RBX`, `1 -> RSI`, `2 -> RDI`, `3 -> R12`, `4 -> R13` (all Windows x64 callee-saved, preserved across `CALL`).
- **Spill Slots:** `reg >= 100` mapped to `[rbp - (sp + 5) * 8]`, keeping `[rbp - 8]..[rbp - 32]` reserved for `RCX, RDX, R8, R9` parameter home slots.
- **M95 Correctness Fixes:**
  1. **Ascending `iv_start` Sort:** Sorted virtual registers by `iv_start` before linear-scan allocation so non-sequential expression temporaries never overlap prematurely with later-starting variables.
  2. **Loop-Aware Live-Range Extension:** Extended `iv_end[v]` across backward `JMP` (`op=19`) CFG edges so loop-invariant values (e.g., loop bound `n` in `cycle i < n`) are not overwritten inside the loop body.

## 2. Empirical Verification (`scripts/test_m95_production_backend.ps1` & `test_m94_native_backend.ps1`)
| Test Case | Condition | Observed Result | Status |
|---|---|---|---|
| `K=3` Spilling vs `K=5` Opt (`test_m94`) | `spill_cnt > 0` vs `spill_cnt == 0` | Both PE32+ EXEs exit `42` | Tested & Verified |
| `10` Simultaneous Live Locals (`test_m95`) | `v0..v9` + `sum10` + `neg` + `nest` + `i` (>5 GPRs) | Old=`125`, IR-Opt=`125`, IR-Unopt=`125` | Tested & Verified |
| `cycle` Loop + Recursive `fib(7)` + 6-Arg `sum6` | Multi-block CFG + backward edge + `CALL` | Old=`70`, IR-Opt=`70`, IR-Unopt=`70` | Tested & Verified |
| Signed `-1` Sentinel Operands (`test_m94`) | `dst=-1`, `s1=-1`, `s2=-1` | `ir_get_i32` decodes `-1` without OOB | Tested & Verified |
