# M109 Compiler and Language Benchmark

- **Compiler Pipeline (`bin/qyn_native.exe` -> Unified IR Default):**
  - Compiles `compiler/qyn_native.ydv` (`238` functions, `~8,830` lines) via Unified IR (`ir_verify` -> `ir_optimize` -> `regalloc_run` -> `ir_codegen_x64_fn` -> `coff_write_obj_ex` -> `coff_link_objects_raw`) in `~6.0s - 7.7s` (`983,040 B` PE32+, deterministic `SHA256=67A3CF5508A46937F850181D6F154F987AB57B78BFD8F504C19380A16B3D53D7`).
- **SIMD AVX2 Kernel (`M109-G`, 5,000 trials):**
  - `N=64`: AVX2 `0 ms` vs Scalar `16 ms`
  - `N=256`: AVX2 `0 ms` vs Scalar `16 ms`
  - `N=1024`: AVX2 `15 ms` vs Scalar `63 ms` (`4.20x`)
  - `N=4096`: AVX2 `47 ms` vs Scalar `234 ms` (`4.98x`)
- **CLI Tools Rebuilt with Unified IR Compiler:** `bin/qadav_lsp.exe`, `bin/qadav_dbg.exe`, `bin/qpk.exe`, `bin/qyn_cli.exe`.
