# M105 Mathematical Foundations

**Date:** 2026-12-03

---

## 1. Proof-Carrying Optimization Witness (#2)
Given IR sequence $I = [i_0, \dots, i_{n-1}]$ and candidate triple $(i, i+1, i+2) = (\text{T\_MATMUL}(d_1, A, B), \text{T\_ADD}(d_2, d_1, \text{bias}), \text{T\_RELU}(d_3, d_2))$:
$$\text{SoundFuse}(i) \iff (\text{blk}(i)=\text{blk}(i+1)=\text{blk}(i+2)) \land (\text{ty}(d_1)=\text{ty}(d_2)=\text{PTR}) \land \forall j > i+2,\; \text{reads}(j) \cap \{d_1, d_2\} = \emptyset$$
Under $\text{SoundFuse}(i)$, replacing the triple with $\text{T\_FUSED\_LINEAR\_RELU}(d_3, A, B, \text{bias})$ preserves observable state for all live vregs while reducing static IR cost from $16 + 4 + 2 = 22$ to $18$ and eliminating two intermediate tensor buffers.

## 2. Predictive Arena Sizing (#6) & Compression Selection (#8)
- **Contiguous 16B-Aligned Arena:**
  $$B_{\text{arena}}(K, N) = K \cdot \left\lceil \frac{32 + 8(N + 1)}{16} \right\rceil \cdot 16$$
- **Adaptive Compression Policy:**
  $$\rho(T) = \frac{1}{|T|} \sum_{x \in T} \mathbb{I}[|x| < 10^{-6}], \qquad \text{Mode}(T, \tau) = \begin{cases} \text{SPARSE} & \rho(T) \ge 0.65 \\ \text{QUANT\_Q8} & \tau \ge 0.05 \\ \text{DENSE\_F64} & \text{otherwise} \end{cases}$$

## 3. Multi-Scale QNMF Routing (#12) & Confidence Gating (#11)
- **Adaptive Neural Gating:** For hidden ReLU $h_j = \max(0, w_{1,j}^\top x + b_{1,j})$, output is skipped and `ABSTAIN (-1)` returned iff $\max_j h_j < \tau_{\text{low}}$.
- **Two-Scale QNMF Routing:** Coarse score $c_s = \sum_{i=0}^{\lfloor D/2 \rfloor - 1} q_i k_{s,i}$; fine score $f_s = c_s + \sum_{i=\lfloor D/2 \rfloor}^{D-1} q_i k_{s,i}$ is evaluated only for slots passing $c_s > 0.1$.

## 4. Quantum-Inspired Rank-1 Factorization (#16), Tensor-Network Planning (#17) & Variance Propagation (#19)
- **Power-Iteration Rank-1 Compression:**
  $$u^{(t+1)} = \frac{W v^{(t)}}{\|W v^{(t)}\|_2}, \qquad v^{(t+1)} = W^\top u^{(t+1)}, \qquad \text{MSE} = \frac{1}{mn}\|W - u v^\top\|_F^2$$
- **3-Chain Contraction Cost:**
  $$C_{(AB)C} = d_0 d_1 d_2 + d_0 d_2 d_3, \qquad C_{A(BC)} = d_1 d_2 d_3 + d_0 d_1 d_3$$
  Choosing $\arg\min \{C_{(AB)C}, C_{A(BC)}\}$ yields $32\times$ FLOP reduction ($512$ vs $16{,}384$) for $(64 \times 2)(2 \times 64)(64 \times 2)$.
- **First-Order Variance Propagation:**
  $$\mu_y = w^\top \mu_x + b, \qquad \sigma_y^2 = \sum_{i=1}^n w_i^2 \sigma_{x,i}^2$$

## 5. Top-$K$ Error-Feedback Sparsification (#21) & Weighted Decomposition (#23)
- **Error Feedback:**
  $$\tilde{g}_t = g_t + e_{t-1}, \qquad \text{tx}_t[i] = \tilde{g}_t[i] \cdot \mathbb{I}[|\tilde{g}_t[i]| \ge \tau], \qquad e_t = \tilde{g}_t - \text{tx}_t$$
- **Weighted Row Partitioning:** Worker $w$ receives $\lfloor R \cdot \omega_w / \sum_j \omega_j \rfloor$ rows, with the final worker absorbing any integer remainder so $\sum_w \text{span}_w = R$.
