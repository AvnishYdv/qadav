# QNMF Next-Generation Architecture Specification (M116 Phase 0H)

This document strictly separates: **(1) Existing Verified Capabilities**, **(2) Phase 0H Validated Innovations**, **(3) Mathematical Hypotheses**, and **(4) Future Research Ideas**.

---

## 1. Existing Verified QNMF Capabilities (Phase 0F Baseline)
- `QnmfV4Fabric`: $S$ slotted $d \times d$ outer-product associative matrices with Gram-Schmidt residual update (`qnmf_v4_store`) and iterative delta rule (`qnmf_v4_delta_update`).
- `QnmfCompactQ8`: `8.00×` memory compression (`int8` + per-slot `float64` scale) + `Q8PM` FNV-1a corruption-checked persistence.
- `NativeMLP`: Exact 4-group backprop (`<1e-9` FD error) + `GradAccumState` (`<1e-12` vs `K=1`).

## 2. Newly Validated Phase 0H Innovations (Implemented & Tested in `.ydv`)
1. **Prototype-Keyed Top-1 Slot Routing (`qnmf_v4_store_routed`, `qnmf_v4_route_slot_by_key`, `qnmf_v4_query_routed_buf`):**
   - Each slot $s$ maintains a running centroid $\mu_s \in \mathbb{R}^d$.
   - Store routes $(k, v)$ to $\arg\max_{s : \text{load}(s) < C_{\max}} \frac{(\langle k, \mu_s \rangle)^2}{\|\mu_s\|^2}$ (empty slots first), keeping per-slot load $\le \lceil N/S \rceil \ll d$.
   - **Verified impact:** `N=256` retrieval `69.92% -> 98.83%` (`+28.91 pp`) and `5297 ms -> 140 ms` (`37.84×`); 5-seed `N=64` noisy `85.0% -> 98.13%`.
2. **Multi-Hop Clean-Snap Composition (`qnmf_multihop_recall_clean`):**
   - Snaps intermediate hop output $y^{(t)} = M_{s^*} q^{(t)}$ onto the nearest prototype before hop $t+1$, preventing linear noise amplification.
   - **Verified impact:** 5-seed 2-hop (`85.0% -> 100.0%`) and 3-hop (`77.5% -> 100.0%`).
3. **Zero-Copy Word-View Q8 MatVec (`qnmf_q8_make_word_view`, `qnmf_q8_recall_slot_fast`):**
   - Reads 8 packed `int8` weights per `array<int64>` load with pre-quantized `q_int` (`1.29×` faster matvec, `0.000538` max diff, `8.00×` RAM savings).
4. **Zero-Alloc Softmax Cross-Entropy MLP Training (`mlp_train_ce_step_buf`) & `ikj` Fused Linear+ReLU (`ai_fused_linear_relu_fast_into`):**
   - Verified `<1e-9` FD gradient accuracy and `1.34×` fused speedup (`diff=0`).

## 3. Mathematical Hypotheses (Not Yet Full LM Replacement)
- **H1 (Causal Sequence Mixing via Gated Associative State + Learned Query/Key Projections):** Combining a learnable causal recurrent/conv token mixer with routed `QnmfV4Fabric` slots should bridge the causal LM gap (`58.75%` Transformer vs `21.0%` Phase 0F QNMF) while preserving $O(N(Sd + d^2))$ scaling and `92.5%` continual retention.
- **H2 (Hierarchical Coarse-to-Fine Slot Tree):** Replacing $O(S d)$ flat centroid scan with a 2-level $\sqrt{S}$ tree should extend `10×` speedup to $N \ge 4096$.

## 4. Future Research Ideas (Unimplemented — Do Not Claim as Implemented)
- Differentiable end-to-end backprop through `qnmf_v4_route_slot_by_key` + `M_s` fast-weights for language modeling.
- AVX2-accelerated `VPDPBUSD` / `VPMADDWD` Q8 dot-product lowering in `compiler/qyn_regalloc.ydv`.
- Multi-threaded batch slot evaluation once the single-binary dual-worker `CreateThread` `0xC0000005` runtime bug is resolved.

