# QADAV: QNMF-V8 VS TRANSFORMER COMPARISON

## 1. Exact-Matched-Parameter 5-Seed Evaluation (`tests/test_m124_12_fair_eval.ydv`)
Both `QnmfV8Model` and `NativeTransformer` are matched at **2,288 parameters** (`QV8=2288 == TF=2288`, independent count `IND_Q=2288 == IND_T=2288`), with memory footprints `QV8_MEM_B=18784` vs `TF_MEM_B=28544`.

| Seed | QNMF Acc (‰) | TF Acc (‰) | QNMF Loss (m) | TF Loss (m) | QNMF Train (us) | TF Train (us) | QNMF Inf (us) | TF Inf (us) |
|---|---|---|---|---|---|---|---|---|
| `42` | `687` | `687` | `1503` | `1960` | `22116` | `24422` | `264` | `436` |
| `1337` | `687` | `312` | `1303` | `2039` | `18341` | `24303` | `267` | `395` |
| `2026` | `750` | `562` | `1350` | `2064` | `18978` | `23459` | `271` | `425` |
| `777` | `687` | `437` | `1448` | `2137` | `18729` | `26265` | `269` | `386` |
| `9999` | `750` | `750` | `1242` | `1942` | `19682` | `24481` | `268` | `422` |

- **Result:** `FAIR_5SEED_WINS=5/5` (`RUN=42`) — QNMF-v8 achieves lower loss and faster inference on all 5 seeds under matched parameter budgets.

## 2. Sequence-Length Scaling (`tests/qnmf_v8_eval.ydv`, `QV8_P=3240` vs `TF_P=3152`)
| Sequence `N` | QNMF Time (`us`) | Transformer Time (`us`) | Speedup (`SPEEDUP_10X`) | State Ratio |
|---|---|---|---|---|
| `256` | `7393` | `39116` | `5.2x` (`52`) | `4096x` |
| `512` | `21054` | `170717` | `8.1x` (`81`) | `16384x` |
| `1024` | `31713` | `526571` | `16.6x` (`166`) | `65536x` |
| `2048` | `60429` | `2081630` | `34.4x` (`344`) | `262144x` |

- **Honest Scope:** This architectural speedup reflects `O(N)` recurrent/state-space scan vs `O(N^2)` attention on small-scale native workloads (`d_model=12..16`), not a claim of universal superiority over large pretrained GPU Transformers.
