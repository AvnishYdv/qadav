# M93 Register Allocation Report

**Module:** [compiler/qyn_regalloc.ydv](file:///C:/Users/avnis/Downloads/Qadav/compiler/qyn_regalloc.ydv) (`regalloc_run`)
- **Algorithm:** Linear-scan register allocation over live intervals `[iv_start[v], iv_end[v]]` computed across `IRModule` instructions.
- **Spilling:** When active live intervals exceed `max_regs`, selects the interval with the furthest endpoint (`best_end > en`) and spills it to a dedicated stack spill slot (`[rbp - (16 + sp)*8]`).
- **Verification:** Tested with `K=3` physical registers on a 4-live-variable expression `(5+7)*4-6`: `peak_live=4`, `spills=2`, generated `167`-byte x86-64 PE32+ binary executed on Windows with `exit=42`.
