# M110 Evidence Index

| Workstream | Primary Files | Verification Command | Observed Output |
|---|---|---|---|
| `M110-A/B/H` DLL & `.edata` | `compiler/qyn_regalloc.ydv`, `qyn_linker.ydv`, `qyn_native.ydv` | `scripts/test_m110_dll_gc_ckpt_avx2.ps1` | `DLL_IR_OK chars=0x2022 edata_rva=0x5000 edata_sz=123 add=42 ms=40 fadd=4.25 mem=100 dup_reject_rc=3` |
| `M110-C` Multi-Obj Linker | `compiler/qyn_linker.ydv` | `scripts/test_m110_dll_gc_ckpt_avx2.ps1` | `LINKER_MULTI_OBJ_OK`, `LINKED_MULTI_OBJ_RUN rc=42` |
| `M110-D` 3-Gen Self-Hosting | `scripts/bootstrap.ps1`, `bootstrap/stage0/` | `scripts/bootstrap.ps1` | `Stage1==Stage2==Stage3=True` (`1475E403...`, `992,768 B`) |
| `M110-E` GC Root Safety | `stdlib/automem.ydv` | `scripts/test_m110_dll_gc_ckpt_avx2.ps1` | `GC_ROOT_SAFETY_OK traps=2` |
| `M110-F` Staged Checkpoint | `stdlib/qnmf_lowcost.ydv` | `scripts/test_m110_dll_gc_ckpt_avx2.ps1` | `CKPT_STAGED_SAFE_OK bytes=1088` |
| `M110-G` AVX2 Benchmark | `stdlib/avx2_ai.ydv`, `scripts/test_m110_dll_gc_ckpt_avx2.ps1` | `scripts/test_m110_dll_gc_ckpt_avx2.ps1` | `N=64:47vs63ms`, `N=259:46vs219ms`, `N=1024:62vs423ms`, `N=4096:265vs1953ms` |
| `M110-L` Full Regression | `.github/workflows/ci.yml`, `Makefile` | All 29 suites | `29/29` PASS (`0` failed) |
