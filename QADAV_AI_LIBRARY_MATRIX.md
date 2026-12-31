# QADAV AI Library Matrix (`M124.1–M124.15` Audit)

- **Branch:** `ecosystem-hardening`
- **Baseline Commit:** `979a211e7d25f23f4f3931bf7ea363eeea3144c7` (+ Vulkan `VK_BUFFER_USAGE_STORAGE_BUFFER_BIT=32` fix, `VkResult` checks, full-coverage 100% Alice streaming eval, 5-seed benchmark)
- **Primary Core Rule:** Pure `.ydv` (`EXT_CORE_FILES=0`); zero Transformer imports in any `stdlib/qnmf_*.ydv` production path.
- **Note on `ai_native.ydv`:** `stdlib/ai_native.ydv` does **NOT** exist in the repository. `stdlib/transformer_native.ydv` is retained strictly as an isolated comparison baseline for matched-parameter benchmarks (`tests/test_m124_12_fair_eval.ydv`).

## 1. Status Legend

- **IMPLEMENTED:** Concrete, non-stub pure `.ydv` implementation verified by live tests in this repository.
- **PARTIAL:** Real core logic exists, but documented capabilities, hardware acceleration, or scale features remain incomplete.
- **PROTOTYPE:** Small-scale algorithmic or research module demonstrating an idea without production-scale training/serving guarantees.
- **MISSING:** Not yet present in the repository.

## 2. Module-by-Module Inventory (Source-Verified)

| Module | Lines | Procs | Imports | Stub Hits | Category | Status | Verified Capabilities & Honest Limitations |
|---|---:|---:|---|---:|---|---|---|
| `stdlib/tensor_ir.ydv` | 92 | 5 | None | 0 | A. Math / Tensor | **PARTIAL** | 2D float64 tensor wrappers (`tensor2d_from_arr`, `get`, `set`, `add_into`, `matmul_into`). No N-D broadcasting, autograd tape, or strided views. |
| `stdlib/ai_ir.ydv` | 393 | 12 | `tensor_ir` | 0 | A. Math / Tensor | **IMPLEMENTED** | Fused vs unfused linear+ReLU (`ai_fused_linear_relu_into`, multi-threaded `ai_fused_linear_relu_mt_into`). CPU-only. |
| `stdlib/avx2_ai.ydv` | 70 | 5 | `tensor_ir` | 0 | A. Math / Tensor | **IMPLEMENTED** | CPUID AVX2 probe + scalar / unrolled-4 / AVX2 dot product kernels (`ai_dot_avx2_f64`). Dot-product kernel only; general AVX2 matmul/conv library incomplete. |
| `stdlib/memory_ai.ydv` | 167 | 8 | `ai_ir` | 0 | A. Math / Memory | **IMPLEMENTED** | 16-byte aligned arena planner and allocator (`mem_arena_new`, `mem_arena_alloc_f64`, `mem_arena_free`). Manual arena lifetime. |
| `stdlib/gpu_accel.ydv` | 57 | 2 | `vulkan_gpu` | 0 | A. Hardware Dispatch | **PARTIAL** | Probes `nvcuda.dll` (`cuInit`), `vulkan-1.dll`, CPUID AVX2; emits/validates SPIR-V 1.5 compute shader. On Intel HD 520 host: `cuda=0`, `vulkan=1`, `avx2=1`. **No Vulkan QNMF backprop/training kernels.** |
| `internal/qadav_native/vulkan_gpu.ydv` | 1259 | 11 | None | 0 | A. Hardware Dispatch | **PARTIAL** | Pure `.ydv` 42-word vector parity shader (`GPU_VERIFIED_256`) + **317-word SPIR-V 1.5 IEEE-754 float32 matmul shader** (`VK_BUFFER_USAGE_STORAGE_BUFFER_BIT=32`, full `VkResult` checks, reverse-order failure cleanup, `VK_LAYER_KHRONOS_validation` runtime probe), verified on Intel HD 520 (`1×1×1`, `3×5×7`, `17×13×9`, `8×12×8`, QNMF `W_Q` `8×12×12`, `max_err_u6=0`). **GPU scope is matmul & `W_Q` forward projection only — NO GPU backprop/training kernels.** |
| `internal/qadav_native/dataset.ydv` | 199 | 8 | None | 0 | C. Data Loading | **IMPLEMENTED** | QDS binary tensor format (`QDS1`) header validation, min/max normalization, Fisher-Yates shuffle, batch split, tensor read. Complemented by `stdlib/data_pipeline.ydv` (UTF-8 streaming & BPE). |
| `stdlib/data_pipeline.ydv` | 1028 | 42 | None | 0 | C. Data Loading | **IMPLEMENTED** | Strict RFC 3629 UTF-8 validation/streaming with carry + split-UTF-8 boundary safety, configurable `max_tok_bytes` (zero silent truncation), normalization flags (ASCII lower, punct/Hindi danda split), lossless `QTV2` v2 vocab persistence, pure `.ydv` `QBPE` v1 BPE subword tokenizer (`UTF8_BPE_RC=0`, `DP_RC=0`). |
| `stdlib/nn_native.ydv` | 512 | 17 | None | 1 *(err doc)* | B. Baseline NN | **IMPLEMENTED** | Pure `.ydv` MLP forward/train/checkpoint helpers. (`STUB_HITS=1` is error-code comment `-5 = unsupported checkpoint version`.) |
| `stdlib/qnmf_v4.ydv` | 426 | 13 | None | 0 | B. QNMF Research | **PROTOTYPE** | Historical multi-slot associative memory v4 (`qnmf_v4_store`, `delta_update`, `select_slot`). Superseded by `v8`. |
| `stdlib/qnmf_v5.ydv` | 445 | 9 | `nn_native` | 0 | B. QNMF Research | **PROTOTYPE** | Historical sequence model v5 (`qv5_forward_seq`). Superseded by `v8`. |
| `stdlib/qnmf_v6.ydv` | 1838 | 33 | `nn_native` | 0 | B. QNMF Core | **IMPLEMENTED** | Core 15-parameter-array QNMF state, forward/backward primitives, RMSNorm, SwiGLU, delta-rule memory. Reused by `qnmf_v8`. |
| `stdlib/qnmf_v7.ydv` | 1561 | 30 | `nn_native` | 0 | B. QNMF Research | **IMPLEMENTED** | Pure non-Transformer sequence & associative manifold architecture v7. Zero QK^T attention / KV cache. |
| `stdlib/qnmf_v8.ydv` | 1632 | 45 | `nn_native`, `qnmf_v6` | 0 | B. QNMF Production Core | **IMPLEMENTED** | Unified non-Transformer architecture: O(N) gated Delta-Rule + SwiGLU + FWHT + Crystalline slow slots + momentum optimizer (`mu=0.70`, `clip_norm=5.0`). Zero Transformer dependencies. |
| `stdlib/qnmf_framework.ydv` | 789 | 28 | `qnmf_v8`, `patents_ext`, `gpu_accel` | 0 | C. Training & Serving | **IMPLEMENTED** | Unified QNMF-native API: hardware probe, validated `qfw_train_epochs`, `qfw_infer_token` (AAD abstention), **QNFW v3 checkpoint** (232B header, standardized **RFC 2104 HMAC-SHA3-256**, block size `B=136`, `>=256-bit` secret key, 5/5 Python KATs, key rotation, explicit v2→v3 migration, zero downgrade, staged commit, `QFW3_RC=0`). Legacy v2 retained only for explicit migration. |
| `stdlib/qnmf_agent.ydv` | 351 | 14 | `qnmf_v8`, `filesystem`, `sha3` | 0 | D. AI Apps / Agent | **IMPLEMENTED** | Fact binding, multi-hop forward/reverse recall, revocation, causal ECRA inference trace with tamper verification, transactional checkpoints (`begin_tx`/`commit_tx`/`rollback_tx`). |
| `stdlib/qnmf_cognition.ydv` | 146 | 4 | `qnmf_v4`, `nn_native` | 0 | D. AI Apps / Cognition | **PROTOTYPE** | Adaptive inference, multiscale recall, macro skill composition, multihop recall on v4. |
| `stdlib/qnmf_lowcost.ydv` | 376 | 8 | `qnmf_v4` | 1 *(err doc)* | C. Quantization | **PARTIAL** | INT8 quantized v4 slot recall + persistent checkpoint with FNV-1a check (`STUB_HITS=1` is error-code comment `-5`). Not yet ported to v8 full 15-array INT8/INT4 inference. |
| `stdlib/qnmf_p9_research.ydv` | 395 | 14 | `nn_native` | 0 | B. Research | **PROTOTYPE** | SGR research operators and activation derivatives (`SiLU`, `dSiLU`). |
| `stdlib/quantum_ai.ydv` | 158 | 7 | `ai_ir` | 0 | A. Quantum-Inspired | **PROTOTYPE** | Rank-1 compression, MSE, 3-tensor chain planning/execution, boundary checks. Classical simulation only. |
| `stdlib/quantum_neutral.ydv` | 353 | 5 | `quantum_ai`, `memory_ai` | 1 *(real)* | A. Quantum-Inspired | **PARTIAL** | Clifford tableau & statevector simulator (`exec_mode` 1 & 2). `LOW_RANK_MPS` mode 3 explicitly marked unsupported (`-1`/`-3`). No physical QPU (`is_hardware_qpu=0`). |
| `stdlib/patents_ext.ydv` | 637 | 41 | None | 0 | E. Reliability & Safety | **IMPLEMENTED** | Pure `.ydv` implementations for the 25 claimed inventions (14 core + 11 upgraded distinct algorithms in `e1ecea55`, tested `PATENTS_25_FULL_PASS=25/25`). Legal patent filing/grant status is outside repo scope. |
| `stdlib/transformer_native.ydv` | 613 | 15 | `nn_native` | 0 | Baseline Only | **IMPLEMENTED** *(isolated)* | Standalone sinusoidal-pos Transformer used **only** as an external comparison baseline in `tests/test_m124_12_fair_eval.ydv` and Neural Studio. **Zero imports from any `qnmf_*.ydv` file.** |
| `stdlib/ai_native.ydv` | — | — | — | — | — | **MISSING** | Does not exist in repository (referenced in legacy audit prompts; replaced by `qnmf_framework.ydv` + `qnmf_v8.ydv`). |

## 3. Capability Coverage by Category (A–E)

| Category | Status | Present | Still Missing / Planned |
|---|---|---|---|
| **A. Math, Tensor & Acceleration** | **PARTIAL** | 2D tensors, fused linear+ReLU (ST/MT), AVX2 dot product, aligned arenas, Vulkan SPIR-V 1.5 vector parity + **IEEE-754 float32 matmul/QNMF `W_Q` forward projection (`usage=32`, `max_err_u6=0`; `VK_LAYER_KHRONOS_validation` not installed on host)**, classical quantum-inspired sims | General N-D tensor autograd engine, full AVX2 GEMM library, **Vulkan QNMF backprop/training shaders (NOT implemented)**, CUDA/QPU hardware execution |
| **B. QNMF-Native Architecture** | **IMPLEMENTED** | `qnmf_v8` (15 arrays, gated Delta-Rule + SwiGLU + FWHT + Crystalline slots), `qnmf_v6`, `qnmf_v7`, historical `v4`/`v5`, zero Transformer imports; evaluated on **byte-level** Alice pg11 (historical 8K-tok limited run `test_public_corpus_bench.ydv` + **100% full-coverage 5-seed `test_public_corpus_full.ydv`**) | Separate BPE-tokenized public-corpus benchmark, larger multi-layer pretraining & multi-MB/GB corpora |
| **C. Learning, Data & Serving** | **PARTIAL** | `qfw_train_epochs`, **QNFW v3 RFC 2104 HMAC-SHA3-256 (`>=256-bit` key, key rotation, explicit v2→v3 migration, zero downgrade)**, `dataset.ydv` (`QDS1`), `data_pipeline.ydv` (**UTF-8 + `QTV2` v2 + `QBPE` v1 BPE**, separate from byte-level Alice bench), v4 INT8 quantization | v8 INT8/INT4 quantized serving, distributed/multi-node training, LR schedulers, optimizer-state checkpoint resume |
| **D. AI Applications & Agents** | **PARTIAL** | `qnmf_agent.ydv` (fact binding, revocation, ECRA trace, transactional checkpoints), `qnmf_cognition.ydv` (prototype) | Retrieval-augmented pipeline over `db_native`/corpus, multi-tool sandboxed agent runtime |
| **E. Reliability, Safety & Governance** | **IMPLEMENTED** | `patents_ext.ydv` (25/25 technical checks incl. `QEMWV`, `AAD`, `BARAT`, `SEA`, `EEA`, `QESI`, `MCTP`, `TTPCR`, `QERA`, `CBSRCPP`, `RSCA`, `CTSA`, `PCC`), **QNFW v3 standardized RFC 2104 HMAC-SHA3-256 authentication (minimum 256-bit key, constant-time 32-byte tag check, staged load-verify-then-commit; distinct from legacy v2 `SHA3-256(key||meta||payload)` format retained only for explicit migration)**, `qfw_infer_token` abstention | Caller-managed key storage; OS swap/hibernation, crash dumps & caller copies remain outside library memory-clearing control; formal ECE/Brier calibration on large held-out benchmarks; legal patent status outside repository |

## 4. QNMF-Native Independence Check

- Command executed: `Select-String -Path stdlib\qnmf*.ydv -Pattern "transformer|qkt|kv_cache"`
- Result: **0 imports** of `transformer_native.ydv`, **0** QK^T attention matrices, **0** KV-cache implementations inside any `stdlib/qnmf_*.ydv` file. Every match was a comment stating zero Transformer components.
- `stdlib/qnmf_framework.ydv` imports only: `qnmf_v8`, `patents_ext`, `gpu_accel`.
