# M92 Real Software Suite Report (7/7 Native Apps)

| # | Program | Features Exercised | Compile | Run | Output |
|---|---|---|---:|---:|---|
| 1 | `examples/m92_apps/p1_collection_lib.ydv` | `Vec<T>`, `Map<K,V>`, `TextMap<V>`, `Set<T>`, `for-in` | 0 | 0 | `P1: first=99 pop=100 m15=225 edges=128 set_len=2` |
| 2 | `examples/m92_apps/p2_multimod_app.ydv` | 7 modules + `import vec as vmod` + `Set<T>` + `Result<T,E>` | 0 | 0 | `P2: total=350 hi=95 lo=72 uniq=3 ms=0` |
| 3 | `examples/m92_apps/p3_dataset_processor.ydv` | `filesystem`, CSV parsing, `Vec<int64>`, `iterator` | 0 | 0 | `P3: count=6 sum=240 min=7 max=89 mean=40` |
| 4 | `examples/m92_apps/p4_generic_algos.ydv` | `numeric`/`comparable` generic algorithms, `Box<T>` | 0 | 0 | `P4: clamp=100 max=42 box=42 idx=2` |
| 5 | `examples/m92_apps/p5_result_option_app.ydv` | `Result<T,E>`, `Option<T>`, exhaustive `match` | 0 | 0 | `P5: v_ok=12 err_caught=1 port=8080 fallback=3000` |
| 6 | `examples/m92_apps/p6_cli_tool.ydv` | `GetCommandLineA`, `filesystem`, `time` | 0 | 0 | `P6: cmd_len=52 exists=1 read=CLI_OK ms=0` |
| 7 | `examples/m92_apps/p7_compiler_lexer_ir.ydv` | Stack-based IR VM (`variant IROp`, `Vec<int64>`, `match`) | 0 | 0 | `P7: vm_result=42` |
