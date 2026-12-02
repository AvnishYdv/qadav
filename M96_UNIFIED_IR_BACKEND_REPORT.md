# M96 Unified IR Backend Report

**Milestone:** M96  
**Primary Source:** `compiler/qyn_native.ydv` (`_qyn_is_ir_compatible`, `qyn_ir_backend_compile_to_pe`, `qyn_compile_source_to_pe_buf_ex`, `main`)  

## 1. Architectural Changes
1. **Default Pipeline Promotion:** `qyn_compile_source_to_pe_buf_ex` now routes compatible programs through `qyn_ir_backend_compile_to_pe` by default (`bin/qyn_native.exe foo.ydv -o foo.exe`) without requiring `--ir-backend`.
2. **Differential Opt-Out (`--legacy-emitter`):** Added `--legacy-emitter` (`inc_ctx+16100 = 1`) so differential test suites can compare the unified IR backend against the legacy direct emitter.
3. **Explicit Unsupported Diagnostic (`code=24`):** When `--ir-backend` is explicitly requested on source containing unsupported constructs (`record`, `variant`, `array`, `tensor`, `for`, `say`, `import`, `declare`, `float64`, string literals), the compiler fails explicitly with `code=24` and never silently falls back.
4. **False-Positive Fix in `_qyn_is_ir_compatible`:** Fixed 1-byte keyword prefix collision where `fib` matched `for` (`len=3, 'f'`) by checking `b0` and `b1` (`for`=`102,111`, `say`=`115,97`).
5. **Incremental Cache Parity (`--incremental`):** Updated `inc_ctx+16048` (`2` for IR-backend output) so `main()` skips overwriting the COFF-linked PE while still invoking `qyn_inc_write_cache` (`M94` TEST 5 `cache=True`).
6. **Code Size Optimization:** Removed dead M94 `qyn_fn_ir_*` stub calls and `--emit-ir` so `.text` stays within the legacy PE `524,800`-byte emitter buffer.
