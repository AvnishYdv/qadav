# M106 QNMF Cost-Efficiency Report (`stdlib/qnmf_lowcost.ydv`)

**Date:** 2026-12-03

---

## 1. Architecture: `QnmfCompactQ8`
Baseline `QnmfV4Fabric` stores $S$ slot matrices of size $D \times D$ in `float64` ($8 S D^2$ bytes). `qnmf_q8_from_v4` quantizes each slot matrix $M_s$ independently to signed `int8` with per-slot scale $\alpha_s = \max_{i,j} |M_{s,ij}| / 127$:
$$\hat{M}_{s,ij} = \text{round}\!\left(\frac{M_{s,ij}}{\alpha_s}\right) \in [-127, 127], \qquad \tilde{y} = \alpha_s \cdot (\hat{M}_s q)$$

## 2. Multi-Seed Controlled Results (`scripts/test_m106_low_cost_ai.ps1` TEST 2)
- **Configuration:** $D=16, S=8$, 5 seeds (`42, 123, 999, 2026, 7777`).
- **Storage Cost:** `float64` baseline = `16,384 B`; `QnmfCompactQ8` = `2,048 B` (**`8.00x` exact slot matrix reduction**, plus `64 B` for `8` scales).
- **Continual Retention (`RetA`):**
  - Seed `42`: `4/4`
  - Seed `123`: `4/4`
  - Seed `999`: `4/4`
  - Seed `2026`: `4/4`
  - Seed `7777`: `4/4`
  - **Mean:** `4.0/4` (`100%`), **Median:** `4/4`, **StdDev:** `0.0`.
- **Sequence-Length Scaling vs Transformer (`scripts/benchmark_qnmf_vs_transformer.ps1`):** QNMF maintains $O(d^2 + Nd)$ memory vs Transformer $O(N^2 + Nd)$, yielding `32.5x` lower sequence memory at $N=2048, d=64$ while `QnmfCompactQ8` further compresses the $d^2$ slot state by `8x`.
