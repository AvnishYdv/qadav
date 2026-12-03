# M110 Legacy Backend Retirement Report

## Production Dependency Matrix
| Component | Unified IR | Legacy | External Tool | Final Status |
|---|---|---|---|---|
| EXE generation | Default (`ir_compat==1`) | Opt-in (`--legacy-emitter`) | None | **Unified IR Default** |
| DLL generation | Default (`ir_compat==1`) | Opt-in (`--legacy-emitter`) | None | **Unified IR Default** |
| Object generation | `coff_write_obj_ex` | None | None | **Pure Qadav Unified IR** |
| Compiler self-build | `[IR-BACKEND] fns=241` | None (Seed updated) | None | **100% Unified IR** |
| Runtime linking | `coff_link_objects_raw`/`_dll` | None | None | **Pure Qadav Linker** |
| Debug build | `.qdbg` (`qadav_dbg.exe`) | None | None | **Pure Qadav** |

- **Honest Scope:** Legacy codegen remains in `compiler/qyn_native.ydv` strictly behind `--legacy-emitter` for differential tests and legacy-only constructs (`tensor<...>`, `ethical_boundary`, `@vec256`, `pcc_*`). No hidden legacy fallback occurs on `--ir-backend` (explicit `code=24` verified in `test_m96_unified_compiler.ps1`).
