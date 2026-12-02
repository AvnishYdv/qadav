# M98 Historical Progress Reconciliation

**Audit Date:** 2026-12-03  
**Authoritative Ledger:** `docs/PROGRESS_LEDGER.md`

## 1. Preserved Historical Trajectory (Never Reset to Zero)

| Milestone | Historically Reported | Recalculated / Verified | Methodology & Cause of Change |
|---|---:|---:|---|
| M88-P4 | 74% | 74% (Preserved) | Historical report baseline |
| M88-P8 | 76% | 76% (Preserved) | Historical report baseline |
| M88-P9 | 82% | 82% (Preserved) | Carry-forward baseline prior to P12 |
| M88-P12 | 85% | 85% (Preserved) | +3% over P9 (`array<T>`, 2-pass calls, SHA3-256, $D=16$ QNMF) |
| M88-P13 | 88% | 88% (Preserved) | +3% over P12 (`move`, Schannel TLS, WOTS, $D=16/32/64$ QNMF) |
| M88-P14 | 90% | **85.85%** | Category weights `(95,85,80,89,82,86,72,92)` sum to `85.85%` |
| M88-P15 | **92%** | **87.40%** | Category weights `(96,86,82,90,83,88,75,94)` sum to `87.40%` |
| M88-P16 | — | **88.55%** | +1.15% over P15 `87.40%` (`--dll`, QIC v1.0, QNMF ablation, `.qnmf` v2) |
| M89 | — | **89.35%** | +0.80% over P16 (borrow tracking, `move const`, `distributed.ydv`) |
| M90 | — | **90.50%** | +1.15% over M89 (patents `#14/#17/#25`, `--check`, BOM fix, `S1==S4`) |
| M91 | — | **91.25%** | +0.75% over M90 (`agke_tamper`, tensor matmul, `corrupt_pcc`) |
| M92 | — | **92.55%** | +1.30% over M91 (generics `<T>`, 9 stdlib modules, `match`, `for-in`, 7 apps) |
| M93 | — | **93.70%** | +1.15% over M92 (`qyn_ir`, `qyn_regalloc`, `qyn_incremental`, CPUID) |
| M94 | — | **94.85%** | +1.15% over M93 (`qyn_linker`, GPR alloc, `--emit-ir`, native CI) |
| M95 | — | **95.55%** | +0.70% over M94 (`CALL`/Win64 ABI, 4-section COFF linker, `--ir-backend`) |
| M96 | — | **95.95%** | +0.40% over M95 (IR promoted to default, dynamic stack frames, `.bss`) |
| M97 | — | **96.08%** | +0.13% over M96 (IR strings, `emit`/`say`, `array<T>`, `record`/fields, 1 MB `.text`) |
| **M98** | — | **96.13%** (8-cat) / **90.07%** (21-cat Lang) | **+0.05%** in 8-cat ledger (`for-in` IR parity + 3-stage bootstrap); **90.07%** in new 21-category Language Score A |

## 2. Why P15 Reported 92% vs Recalculated 87.40%
In P14 and P15, the narrative headline added `+2%` per milestone (`88% → 90% → 92%`), whereas the underlying 8-category diagnostic rubric in `docs/PROGRESS_LEDGER.md` (`Compiler 20%`, `Self-hosting 15%`, `Native Independence 15%`, `Runtime & Memory 10%`, `Stdlib 10%`, `Concurrency 10%`, `Patents 10%`, `QNMF 10%`) had P15 category scores `(96, 86, 82, 90, 83, 88, 75, 94)`:
$$96(0.20) + 86(0.15) + 82(0.15) + 90(0.10) + 83(0.10) + 88(0.10) + 75(0.10) + 94(0.10) = 19.20 + 12.90 + 12.30 + 9.00 + 8.30 + 8.80 + 7.50 + 9.40 = 87.40\%$$
P16 formally reconciled this arithmetic discrepancy (`4.60%` gap) without deleting any implemented work, and anchored all subsequent M89–M98 ledger increments to `87.40% → 88.55%`.

## 3. How P16 = 88.55% Was Calculated
P16 (`+1.15%` over P15 `87.40%`) used the exact same 8 weights with category scores `(97, 87, 84, 91, 83, 89, 76, 96)`:
$$97(0.20) + 87(0.15) + 84(0.15) + 91(0.10) + 83(0.10) + 89(0.10) + 76(0.10) + 96(0.10) = 19.40 + 13.05 + 12.60 + 9.10 + 8.30 + 8.90 + 7.60 + 9.60 = 88.55\%$$

## 4. Separation of Score A (Language) and Score B (Research Ecosystem)
In M98, we preserve the 8-category `PROGRESS_LEDGER.md` series (`96.13%`) for continuity AND introduce:
- **Score A (21-category Whole Programming Language Completion):** `90.07%` (baseline pre-M98 edit `89.86%` + `0.21%` from M98 `for-in` Unified IR parity).
- **Score B (7-category Pure Research Ecosystem):** `90.40%` (separating QNMF/AI/Patents/Distributed research from compiler/stdlib completion).
The difference between `96.13%` (8-cat) and `90.07%` (21-cat) is a **scoring-method expansion** (adding OS APIs/FFI, Networking/FS, Error/Debugging, Dev Tools, Docs, and deducting for Unified IR parity gaps and Linux/macOS stubs), NOT a loss of existing features.
