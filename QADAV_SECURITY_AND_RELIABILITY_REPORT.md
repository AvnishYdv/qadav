# QADAV SECURITY AND RELIABILITY REPORT

## 1. Compiler & Runtime Memory Safety
- `tests/test_m124_7_raii_adv.ydv`: `M124_7_RAII_ADV_PASS=7/7` on both `--ir-backend` (`42`) and `--legacy-only-ir` (`42`) — sequential scopes, nested early `yield`, error path, loop locals, `move` chains, nested records, `VirtualAlloc`/`VirtualFree`.
- `CI-03` (`11/11` negative compile-time gates: syntax, undeclared, arity, type mismatch, const, mutable borrow conflict, unreachable/non-exhaustive match, use-after-move, UAF, double-free).
- `CI-04` (`rc=99` runtime OOB & `--mem-debug` NULL traps) & `CI-10` (`code=25` non-Send/Sync thread rejection + Schannel TLS roundtrip).

## 2. AI Reliability & Hallucination Evaluation (`tests/test_ai_reliability.ydv`, 100 Samples)
- **Command:** `.\bin\qyn_cli.exe build tests\test_ai_reliability.ydv -o bin\test_ai_reliability.exe; .\bin\test_ai_reliability.exe`
- **Results (`REL_RC=0`):**
  - In-distribution factual accuracy (`keys 0..9`): `REL_ID_FACTUAL=40/40` (`100%`)
  - Logit-margin OOD abstention (`keys 10..15`, margin `< 1.5`): `REL_OOD_ABSTAIN=30/30` (`100%`), `REL_OOD_HALLUC=0/30` (`0%`)
  - Raw softmax `qv8_infer_ecra(..., 0.99)` on unseen keys: `REL_ADV_ECRA=15/30` (demonstrating that margin gating outperforms raw softmax thresholding on small-vocab OOD detection).
- **Honest Scope:** Measured on a controlled 10-fact associative task (`100` samples); does not claim universal zero-hallucination on open-domain natural language.
