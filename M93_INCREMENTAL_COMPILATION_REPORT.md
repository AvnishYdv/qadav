# M93 Incremental Compilation Report

**Module:** [compiler/qyn_incremental.ydv](file:///C:/Users/avnis/Downloads/Qadav/compiler/qyn_incremental.ydv)
- **Dependency Hashing:** FNV-1a 64-bit hash over `compiler_ver | config_flags | entry_src | dep_src[0..N]`, serialized as `QINC:<16-hex-digits>`.
- **Verified Invalidation Cases:**
  - Unchanged entry + deps -> `hit1=1` (cache hit, `0` recompile)
  - Dependency modified -> `miss_dep=0` (invalidated)
  - Compiler version changed -> `miss_ver=0` (invalidated)
  - Corrupted cache file -> `miss_corrupt=0` (safe fallback)
