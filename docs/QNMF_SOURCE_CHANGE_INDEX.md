# QNMF Phase 0H Source Change Index

**Base Commit:** `430429c` (`main`)

| File | Role / Ownership | Added / Modified Symbols | Purpose & Verified Effect |
|---|---|---|---|
| [stdlib/qnmf_v4.ydv](file:///c:/Users/avnis/Downloads/Qadav/stdlib/qnmf_v4.ydv) | Track 1 (Arch & Math) | `qnmf_v4_query_best_buf`, `qnmf_v4_route_slot_by_key`, `qnmf_v4_store_routed`, `qnmf_v4_query_routed_buf` | Top-1 prototype-keyed slot routing + zero-alloc query buffer; `N=256` retrieval `69.92% -> 98.83%`, `37.84×` faster |
| [stdlib/qnmf_cognition.ydv](file:///c:/Users/avnis/Downloads/Qadav/stdlib/qnmf_cognition.ydv) | Track 1 (Arch & Math) | `qnmf_multihop_recall_clean` | Prototype cleanup snap between hops; 2-hop & 3-hop 5-seed accuracy `85.0% / 77.5% -> 100.0%` |
| [stdlib/nn_native.ydv](file:///c:/Users/avnis/Downloads/Qadav/stdlib/nn_native.ydv) | Track 2 (Training) | `nn_exp_f64`, `nn_ln_f64`, `nn_sqrt_f64`, `mlp_train_step_buf`, `mlp_train_ce_step_buf` | Zero-alloc MSE & Softmax+Cross-Entropy training steps; FD error `0` at `1e-9` |
| [stdlib/qnmf_lowcost.ydv](file:///c:/Users/avnis/Downloads/Qadav/stdlib/qnmf_lowcost.ydv) | Track 3 (Perf & Mem) | `qnmf_q8_make_word_view`, `qnmf_q8_recall_slot_fast` | Zero-copy 64-bit word view + int8×int8 accumulation; `1.29×` faster matvec (`0.000538` diff, `8.00×` RAM savings) |
| [stdlib/ai_ir.ydv](file:///c:/Users/avnis/Downloads/Qadav/stdlib/ai_ir.ydv) | Track 3 (Perf & Mem) | `ai_fused_linear_relu_fast_into` | Cache-friendly `ikj` fused linear+bias+ReLU (`1.34×` vs unfused, `diff=0`) |
| [stdlib/transformer_native.ydv](file:///c:/Users/avnis/Downloads/Qadav/stdlib/transformer_native.ydv) | Track 4 (Transformer Baseline) | `NativeTransformer`, `NativeTransformerScratch`, `tf_new`, `tf_param_count`, `tf_forward_seq`, `tf_train_seq_ce`, `_tf_bwd_head`, `_tf_bwd_ffn_wo`, `_tf_bwd_attn`, `_tf_bwd_qkv` | Fair pure-`.ydv` causal Multi-Head Self-Attention + FFN + Residual + LM Head Transformer with exact 2-pass analytical backprop (`FD err = 0` at `1e-9`) |
| [scripts/test_m116_phase0h_math.ps1](file:///c:/Users/avnis/Downloads/Qadav/scripts/test_m116_phase0h_math.ps1) | Verification | — | Finite-difference (`<1e-9`) & Q8-fast parity verification |
| [scripts/bench_m116_phase0h.ps1](file:///c:/Users/avnis/Downloads/Qadav/scripts/bench_m116_phase0h.ps1) | Benchmark | — | Multi-scale (`N=16..256`), 5-seed controlled capability & fused kernel benchmark |

| [stdlib/qnmf_v5.ydv](file:///c:/Users/avnis/Downloads/Qadav/stdlib/qnmf_v5.ydv) | M117 Causal Associative BPTT | `QnmfV5Model`, `QnmfV5Scratch`, `qv5_new`, `qv5_param_count`, `qv5_forward_seq`, `qv5_train_seq_ce`, `_qv5_bwd_head`, `_qv5_bwd_bptt` | Linear $O(N d^2)$ causal state + fast-weight associative BPTT; FD err `0` at `1e-9`; `3.06×` fwd / `2.91×` train speedup at `seq=256`; `40.0%` LM (`+19.0 pp` over `v4`) |
| [scripts/bench_m117_qnmf_v5.ps1](file:///c:/Users/avnis/Downloads/Qadav/scripts/bench_m117_qnmf_v5.ps1) | M117 Benchmark | — | 5-seed LM + multi-scale (`seq=16..256`) `QNMF-v5` vs `NativeTransformer` |
