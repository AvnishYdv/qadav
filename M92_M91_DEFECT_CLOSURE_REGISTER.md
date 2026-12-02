# M92 — M91 Defect Closure Register

| ID | Defect / Bottleneck from M91 | Root Cause | M92 Fix | Status |
|---|---|---|---|---|
| M91-D1 | Compiler syntax error at line 160 (`>56,428` tokens) | `tok_table` (`2097152`) collided with `loop_stack` (`3000000`) | Expanded `ctx` to `16 MB`; moved `loop_stack` to `12000000`, cap `524,287` tokens | **CLOSED** |
| M91-D2 | Imported module `ReadFile` cap at `131,000` bytes | Hardcoded `131000` in `qyn_load_mod_dfs` | Raised to `1,048,000` bytes | **CLOSED** |
| M91-D3 | No compile-time generic functions/records/variants | `qyn_parse_type_id` only handled `array<T>` & concrete types | Full monomorphization + type-param substitution + constraints | **CLOSED** |
| M91-D4 | External host SDKs (`clang`, `dotnet`, `javac`) | Host environment missing SDKs | Externally blocked (unchanged, non-blocking for `.ydv`) | **EXTERNAL** |
