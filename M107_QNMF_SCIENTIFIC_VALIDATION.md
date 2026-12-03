# M107 QNMF Scientific Validation

**Date:** 2026-12-03  
**Modules Audited:** `stdlib/qnmf_v4.ydv`, `stdlib/qnmf_lowcost.ydv`, `stdlib/qnmf_cognition.ydv`

---

## 1. Mathematical & Parameter Verification
- **Trainable Parameters:** `QnmfV4Fabric` stores $S$ associative matrices $M_s \in \mathbb{R}^{D \times D}$ updated via outer-product Hebbian/projection writes (`qnmf_v4_store`); `QnmfCompactQ8` quantizes $M_s$ to signed `int8` with per-slot scale $\alpha_s$.
- **Inference Path:** `qnmf_v4_recall_slot` and `qnmf_q8_recall_slot` compute $y = M_s q$ directly from those stored parameters.

## 2. M107 Generalization & Boundary Experiments (`scripts/test_m107_completion.ps1` TEST 4)
1. **Multi-Task Scale ($D=32, S=12$, 12 Sequential Tasks):**
   - **In-Distribution Recall:** `12/12` (`100%`, threshold `> 0.9`).
   - **Noisy OOD Perturbation (`+0.15` orthogonal noise on unseen combination):** `12/12` (`100%`, threshold `> 0.9`).
2. **Capacity-Overflow Boundary (`S=4` slots with `8` conflicting writes):**
   - Writing `8` orthogonal keys into `4` modulo-mapped slots (`t mod 4`) causes linear superposition in each slot, confirming that QNMF slot capacity is bounded by $S$ (for orthogonal keys) and requires slot expansion or consolidation when tasks exceed $S$.
3. **Fairness Note:** QNMF is not claimed superior to large pretrained Transformers on open-ended NLP; its measured advantage is $O(N)$ vs $O(N^2)$ sequence memory and `8x` INT8 slot compression on CPU-only `8 GB` RAM hosts.
