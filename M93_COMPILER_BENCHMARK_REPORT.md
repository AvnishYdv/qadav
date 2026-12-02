# M93 Compiler Benchmark Report

| Benchmark | Measured Result | Notes |
|---|---|---|
| 1,000-Function Compile + Run | `145 ms` (`compile=0, run=0`) | `fn_table` expanded to `4,096` |
| Self-Bootstrap (`compiler/qyn_native.ydv`) | `BIN==S1==S2==S3==S4` (`MATCH_ALL=True`) | `530,944`-B PE, `.text = 414,935 / 524,288` (`79.1%`) |
| IR Optimizer Reduction | `6` -> `2` active instructions (`chg=6`) | ConstFold + Prop + DCE |
| Standalone PE Size | `1,536` bytes (`85`-B `.text`) | `o6_standalone_pe.ydv` (`exit=42`) |
| M93 6 Real Apps | `6/6 PASS` (`compile=0, run=0`) | `examples/m93_apps/o1..o6` |
