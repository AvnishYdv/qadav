# M96 Register Allocator Stress Report

**Milestone:** M96  
**Primary Source:** `compiler/qyn_regalloc.ydv` (`regalloc_run`, `ir_codegen_x64`)  

## 1. Dynamic 16-Byte-Aligned Stack Frame & Spill Fixes
1. **Dynamic Frame Calculation:** Replaced the fixed `520`-byte stack frame with a pre-codegen scan of `ALLOCA` instructions (`tot_alloca`) and spill count (`ra.spill_cnt`):
   - `raw_frame = ((ra.spill_cnt + 8) * 8) + tot_alloca + 320`
   - `frame_sz = (((raw_frame + 15) / 16) * 16) + 8` (guarantees Win64 16-byte alignment after `push rbx/rsi/rdi/r12/r13` + return address).
2. **1 MiB Stack-Frame Guard:** If `frame_sz > 1048576`, `ir_codegen_x64` returns `-2` cleanly without emitting an unsafe prologue.
3. **Scratch Slot Separation:** Moved `ARG_SET`/`CALL` temporary argument spill slots from `[rsp+256]` to `[rsp+160]` so outgoing call arguments never collide with callee-saved spill slots or `ALLOCA` regions (`>= 320`).

## 2. Stress Test Results (`scripts/test_m96_unified_compiler.ps1`)
- **50-Live-Variable Spill Stress (TEST 3):** `x0..x49` live simultaneously + `add2(tot, 7)` -> `exit=57` on both unified IR default path and `--legacy-emitter`.
- **2 KB Dynamic `ALLOCA` + >1 MiB Guard (TEST 4):** `ALLOCA 2048` + `STORE` + `LOAD` produces standalone PE `alloca2k.exe` returning `42`; `ALLOCA 2000000` returns `ov_rc = -2`.
- **10-Live-Variable + Nested Call + Negative (M95 TEST 2):** Re-verified `exit=(125,125,125)`.
