# M110 Self-Hosting Regression Report

- **Command:** `powershell -ExecutionPolicy Bypass -File scripts/bootstrap.ps1`
- **Results:**
  - `Stage 0` (`bootstrap/stage0/qyn_stage0_seed.exe`): Verified `SHA256=1475E40309AEC71CF7F85F5B9A3215983E90FAD8DD9CF84E8AA270E36534801C` (`992,768 B`)
  - `Stage 1` (`[IR-BACKEND] fns=241`): `1475E403...`, `992,768 B`, `6605.75ms`
  - `Stage 2` (`[IR-BACKEND] fns=241`): `1475E403...`, `992,768 B`, `7532.37ms`
  - `Stage 3` (`[IR-BACKEND] fns=241`): `1475E403...`, `992,768 B`, `9000.11ms`
  - `Fixed-Point Check: Stage2==Stage3=True | Stage1==Stage2==Stage3=True`
- **Additional Self-Compilation Check (`test_m109_selfhost_gc_qnmf.ps1`):** `SELFHOST_IR_3GEN sha256=1475E40309AEC71CF7F85F5B9A3215983E90FAD8DD9CF84E8AA270E36534801C user_rc=42`.
