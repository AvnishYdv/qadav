# QADAV AI RELIABILITY RESEARCH

## 1. Controlled 100-Sample Evaluation (`tests/test_ai_reliability.ydv`)
- **Command:** `.\bin\qyn_cli.exe build tests\test_ai_reliability.ydv -o bin\test_ai_reliability.exe; .\bin\test_ai_reliability.exe`
- **Results (`REL_RC=0`):**
  - In-distribution factual accuracy (`keys 0..9`, 40 queries): `REL_ID_FACTUAL=40/40` (`100%`)
  - Logit-margin OOD abstention (`keys 10..15`, margin `< 1.5`, 30 queries): `REL_OOD_ABSTAIN=30/30` (`100%`), `REL_OOD_HALLUC=0/30` (`0%`)
  - Baseline comparison (raw softmax `qv8_infer_ecra(..., 0.99)` on unseen keys): `REL_ADV_ECRA=15/30` (15 false accepts vs 0 with margin gating)
  - Total evaluated samples: `REL_TOTAL_SAMPLES=100`

## 2. Extended 512-Token & Unlearning Checks (`tests/qnmf_v8_eval.ydv`)
- `QV8_ECRA_ABSTAINS=512`, `QV8_ECRA_OOD_HALLUC=0`
- Surgical unlearning: `QV8_UNLEARN_REVOKED_RECALL_PCT=0`, `QV8_UNLEARN_PRESERVED_PCT=100`, `QV8_SURGICAL_UNLEARN=PASS`
- Tamper resistance: `QV8_QERA_CLEAN=0`, `QV8_QERA_TAMPER_TRAP=-4`

## 3. Scope & Limitations
Zero hallucination is measured strictly on these controlled associative and OOD-key benchmarks (`40/40` ID, `30/30` OOD, `512` OOD tokens). It does not establish zero hallucinations on open-domain natural language generation.
