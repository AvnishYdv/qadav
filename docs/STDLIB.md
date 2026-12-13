# Qadav Standard Library Reference (`stdlib/`)

The Qadav Standard Library consists of **48** pure-`.ydv` modules in `stdlib/`, compiling natively with `--ir-backend` and zero libc / C / Go / Python dependencies.

## Module Inventory (48 Modules)

| Category | Modules | Key Capabilities & Hardening |
|---|---|---|
| **Core I/O & System** | `io.ydv`, `string.ydv`, `filesystem.ydv`, `time.ydv`, `concurrency.ydv` | `emit_text`/`emit_i64`/`emit_f64` (IEEE-754 bit check), `read_line`; UTF-8 validator (16MB fail-closed) + `str_{slice,trim,contains,split,parse_i64}`; `GetFileSizeEx` 64-bit file I/O + `fs_{free_buf,getcwd,getenv,setenv,is_dir,rename,list_dir}` + `path_*`; `time_now_us`, `time_unix_ms`, `time_utc_iso`; `CreateThread` pool & channels with `EBUSY (-2)` destroy guards |
| **Memory & Collections** | `memory.ydv`, `automem.ydv`, `collections.ydv`, `collections_rt.ydv`, `map.ydv`, `set.ydv`, `vec.ydv`, `iterator.ydv`, `option.ydv`, `result.ydv` | `QRegion` arena, `QSlab` generation-tagged slab pool, `SafeBuffer`, `MemTracker` + `ProvPtr`, `AutoHeap` RC/cycle GC, `Map<K,V>`/`TextMap`, `Set<T>`, `Vec` (grow-before-write bounds-safe), `Option<T>`, `Result<T,E>` |
| **Math, Linear Algebra & Algorithms** | `math.ydv`, `statistics.ydv`, `linear_algebra.ydv`, `sort.ydv`, `graph.ydv` | `isnan_f64`, `isinf_f64`, `floor/ceil/round/exp/ln/log2/log10/tan/tanh/atan/atan2/pow_f64`, `fft_radix2_f64` (12-XMM/AVX2), `gcd`/`lcm_i64`; `stats_{mean,variance_pop,variance_sample,std_dev,min,max,median}`; `vec_*`, `mat_vec_mul`, `mat_mul`; 2-pass cache-resident `radix_sort_i64`; 1-bit L1 bitset BFS & Dijkstra |
| **Data, Networking & Security** | `json.ydv`, `csv.ydv`, `codec.ydv`, `http.ydv`, `ed25519.ydv`, `semver.ydv` | Overflow/`INT64_MIN`/delimiter-hardened `json_*`/`csv_*`; RFC 8032 `ed25519` (`BCryptGenRandom` CSPRNG, secret zeroization, `[8]A` small-order rejection); `http` full 15-byte `Content-Length` parser + Schannel TLS; SemVer 2.0 parser/matcher |
| **AI, QNMF, AVX2 & Extensions** | `ai_ir.ydv`, `avx2_ai.ydv`, `memory_ai.ydv`, `nn_native.ydv`, `tensor_ir.ydv`, `transformer_native.ydv`, `qnmf_v4.ydv`, `qnmf_v5.ydv`, `qnmf_v6.ydv`, `qnmf_v7.ydv`, `qnmf_v8.ydv`, `qnmf_agent.ydv`, `qnmf_cognition.ydv`, `qnmf_lowcost.ydv`, `qnmf_p9_research.ydv`, `unified_lcm.ydv`, `quantum_ai.ydv`, `quantum_neutral.ydv`, `dist_sched.ydv`, `patents_ext.ydv`, `inference_engine.ydv`, `qadav_dll_exports.ydv` | `QNMF-v4..v8+` continual state-space models, `SGR-SM` / `AMDER`, `ECRA` confidence abstention, `QERA` SHA3-256 attestation, `NativeMLP` / `NativeTransformer` baselines, AVX2/FMA linear+ReLU, and defensive patent primitives |

## Verification Commands

```cmd
bin\qadav_stdlib_verify.exe
bin\qyn_native.exe tests\test_stdlib_audit_mission3.ydv -I stdlib --ir-backend -o bin\_m3.exe && bin\_m3.exe
bin\qyn_native.exe tests\test_area_c_stdlib_hardening.ydv -I stdlib -I internal\qadav_native --ir-backend -o bin\_c.exe && bin\_c.exe
```
