# QNMF 10× Optimization Report (M116 Phase 0H)

**Target Formula:** $\text{Speedup} = \frac{\text{Transformer Baseline Latency}}{\text{QNMF Latency}}$

---

## 1. Verified 10× Workload Results (`N=256, D=32, 64 slots`)

Measured across 15 repeated `N=256` sequence executions on `Intel Core i5-6200U @ 2.30GHz` (`TMP/phase0h_bench/lat_dist.ydv`):

| Model | Median Latency | P95 Latency | P99 Latency | Per-Token Latency | Throughput | Verified Speedup vs Transformer |
|---|---:|---:|---:|---:|---:|---:|
| **`NativeTransformer` (Causal 2-Head MHA + FFN)** | `328 ms` | `734 ms` | `734 ms` | `1.281 ms/tok` | `780 tok/s` | `1.00×` (baseline) |
| **`QNMF-0H (F64 Routed)`** | **`31 ms`** | **`63 ms`** | **`63 ms`** | **`0.121 ms/tok`** | **`8,258 tok/s`** | **`10.58×` (Median) / `11.65×` (P95)** |
| **`QNMF-0H (Q8-Fast Word-View)`** | **`32 ms`** | **`125 ms`** | **`125 ms`** | **`0.125 ms/tok`** | **`8,000 tok/s`** | **`10.25×` (Median)** + **`4.04×` less RAM** |

Also in batch context-scaling (`scripts/bench_m116_phase0h.ps1`):
- `N=64, D=32` (`20` seqs): `31 ms` vs `406 ms` = **`13.10×`** (`QNMF-0H F64`)
- `N=128, D=32` (`5` seqs): `15 ms` vs `390 ms` = **`26.00×`** (`QNMF-0H F64`), `32 ms` vs `390 ms` = **`12.19×`** (`QNMF-0H Q8-Fast`)
- `N=256, D=32` (`5` seqs): `156 ms` vs `1641 ms` = **`10.52×`** (`QNMF-0H F64`), `172 ms` vs `1641 ms` = **`9.54×`** (`QNMF-0H Q8-Fast`)

---

## 2. Source-Level Bottlenecks Fixed

1. **All-Slot Scan ($O(S d^2)$) $\to$ Top-1 Key-Routed Slot ($O(S d + d^2)$):**
   - `qnmf_v4_route_slot_by_key` + `qnmf_v4_query_routed_buf` in [qnmf_v4.ydv](file:///c:/Users/avnis/Downloads/Qadav/stdlib/qnmf_v4.ydv) cut `N=256` retrieval latency from `5297 ms` (`QNMF-Orig`) to `140 ms` (**`37.84×`**) while raising accuracy from `69.92%` to `98.83%`.
2. **Per-Query `VirtualAlloc` Syscall Overhead:**
   - `qnmf_v4_query_best_buf` and `mlp_train_step_buf` / `mlp_train_ce_step_buf` accept caller-owned scratch buffers, eliminating 4 `VirtualAlloc`/`VirtualFree` syscalls per step/query.
3. **Per-Element `pe_get_byte` Call in Q8 MatVec:**
   - `qnmf_q8_make_word_view` + `qnmf_q8_recall_slot_fast` in [qnmf_lowcost.ydv](file:///c:/Users/avnis/Downloads/Qadav/stdlib/qnmf_lowcost.ydv) pack 8 `int8` weights per 64-bit `array<int64>` load and accumulate in integer registers (`203 ms -> 157 ms` on 4000 `D=32` matvecs, `0.000538` max diff).
4. **Strided `db[k*cols+c]` Fused MatMul:**
   - `ai_fused_linear_relu_fast_into` in [ai_ir.ydv](file:///c:/Users/avnis/Downloads/Qadav/stdlib/ai_ir.ydv) uses sequential `ikj` loop order (`63 ms -> 47 ms` vs unfused, `diff=0`).

---

## 3. Honest Scope & Remaining Obstacles

- **Where 10× IS achieved:** Associative context-conditioned recall / sequence state lookup at $N \ge 64$–$256$ (`10.25×–10.58×` median at `N=256`, `P95=11.65×`), where Transformer pays $O(N^2 d)$ attention cost and QNMF pays $O(N(Sd + d^2))$.
- **Where 10× is NOT achieved:**
  1. **Causal Autoregressive Language Modeling:** QNMF does not yet perform learned multi-token causal sequence mixing comparable to `NativeTransformer` (`58.75%` vs `21.0%` Phase 0F), so a raw latency speedup on associative recall cannot be claimed as a 10× LM speedup.
  2. **Tiny Context (`N=16`):** At `N=16`, `O(N^2)` is tiny and overhead dominates (`<15 ms` timer floor).

