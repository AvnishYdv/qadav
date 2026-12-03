# M105 Comparative Benchmarks

**Date:** 2026-12-03  
**Hardware:** Windows 10/11 x64 CPU-only (`8 GB` RAM target, `GetTickCount64` millisecond timer)  
**Test Script:** [test_m105_innovations.ps1](file:///c:/Users/avnis/Downloads/Qadav/scripts/test_m105_innovations.ps1)

---

| Innovation | Baseline | M105 Method | Measured Result | Verdict |
|---|---|---|---|---|
| **#2 PCO + #3 Predictive Resource** | Unfused `T_MATMUL->T_ADD->T_RELU` | `ir_pco_verify_fuse` + `ir_ai_fuse` + `ir_predict_resources` | FLOPs `96->80`, Mem `768->256 B`, Cost `23->19` (`-17.4%` cost, `-66.7%` temp mem) | **Advantage** |
| **#6 Predictive Memory Planning** | `200 x 10` individual `VirtualAlloc` calls | `mem_plan_arena_bytes` + 1 contiguous `QRegion`/slab | `arena_ms=0` vs `indiv_ms=31` (`<1 ms` vs `31 ms`) | **Clear Advantage** |
| **#10 Tiled MatMul ($32\times 32$, $B=8$)** | Naive 3-loop `tensor2d_matmul_into` | 6-loop `ai_tiled_matmul_into` | `tiled32_ms=31` vs `naive32_ms=16` (`20` reps) | **Disadvantage at $32\times 32$** (fits in L1; tiling helps only when $>32\text{ KB}$) |
| **#11 Adaptive Neural Compute** | Always-on full forward pass | `nn_adaptive_infer` ($\tau_{\text{low}}$ gating) | `adapt_p=1` (pass) and `abstain=-1` (early exit) | **Advantage** (avoids output layer + flags uncertainty) |
| **#13 Compositional Skill Synthesis** | Multi-hop runtime traversal (`2` hops) | `skill_compose_macro` (compiled 1-slot macro) | `macro_hops=2`, direct recall `out[2] >= 0.8` | **Advantage** ($2\times$ fewer slot lookups on reuse) |
| **#16 Quantum-Inspired Rank-1** | Dense $m \times n$ matrix ($4$ floats) | `qi_rank1_compress` ($u, v$ = $4$ floats; scales as $m+n$ vs $mn$) | `rank1_mse_x1000=0` on rank-1 matrix | **Advantage** on low-rank structure; **lossy** on full-rank |
| **#17 Tensor-Network 3-Chain** | Naive left-to-right $(AB)C$ | `tn_plan_chain_3` ($64\times 2 \times 64 \times 2$) | Selects `tn_order=1` (`512` vs `16,384` FLOPs = `32x` fewer FLOPs) | **Clear Advantage** |
| **#21 Top-$K$ Comm Compression** | Full dense gradient transmit (`4/4`) | `dist_topk_sparsify` ($\tau=0.5$) + residual error feedback | `sent=2/4` (`50%` payload reduction), exact residual `0.1` | **Advantage** |
| **#24 Online Micro-Probe Scheduler** | Static `ai_fused_linear_relu_into` (`10,000` calls) | `sched_online_probe_dispatch` (`20k` probe + `10k` calls) | `online_ms=16` vs `static_ms=15` (`+6.7%` overhead) | **Rejected** |
