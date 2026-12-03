# M104 QNMF Mathematical Advancement — QNMF-v4 (`stdlib/qnmf_v4.ydv`)

**Date:** 2026-12-03  
**Baseline Preserved:** `docs/QNMF_MATH_SPEC.md`, `scripts/test_p13_qnmf_dynamic_slots.ps1`, `scripts/test_p14_qnmf_advanced.ps1`

---

## 1. Mathematical Formulation of QNMF-v4
QNMF-v4 (`QNMFv4Engine` in `stdlib/qnmf_v4.ydv`) preserves QNMF's interference-free slot-keyed associative memory without replacing it with Transformer self-attention:

1. **Orthogonal Slot-Keyed Storage:**
   - Memory consists of $S$ discrete slots, each storing a $D \times D$ associative matrix $M_s \in \mathbb{R}^{D \times D}$ and a slot key vector $k_s \in \mathbb{R}^D$.
   - Writing association $(x, y)$ into slot $s$ updates:
     $$M_s \leftarrow M_s + \eta \, y x^\top$$
     where $x, y \in \mathbb{R}^D$ are unit-normalized or orthogonalized basis vectors.
2. **Cosine-Similarity Slot Routing:**
   - Given query $q \in \mathbb{R}^D$, slot similarity is computed as:
     $$\text{sim}(q, k_s) = \frac{q \cdot k_s}{\|q\|_2 \|k_s\|_2 + \epsilon}$$
   - Retrieval selects $s^* = \arg\max_s \text{sim}(q, k_s)$ if $\max_s \text{sim}(q, k_s) \ge \tau_{\text{conf}}$, and **abstains** (`-1`) if below threshold.
3. **Continual Learning (`CONT_ABC` Retention):**
   - By routing Task A, Task B, and Task C into orthogonalized slots, previously learned Task A associations remain intact (`RetA = 4/4` per seed across 5 seeds = `20/20`) without catastrophic forgetting.
4. **Unchained Transition Rejection:**
   - Queries for unchained/non-existent pairs fall below the similarity/activation margin and return `0/4` false positives per seed (`0/20` total).
5. **Compositional Multi-Step Planner:**
   - `qnmf_v4_plan` executes bounded breadth-first search over learned QNMF-v4 transitions (`0 -> 1 -> 2 -> 3`), returning exact hop count (`0->3_hops=3`) for reachable goals and explicit abstention (`0->6_abstain=-1`) for unreachable goals.
