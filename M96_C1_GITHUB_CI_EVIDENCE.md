# M96-C1 GitHub CI Evidence

**Tested Commit:** `def6805bea9b004396a077713fc5affe62d1dbcd`  
**Workflow:** `Native CI` (`.github/workflows/ci.yml`)  
**GitHub Actions Run ID:** `46862016854`  
**Run URL:** `https://github.com/AvnishYdv/qadav/actions/runs/46862016854`  
**Job:** `native-bootstrap-and-test` (`windows-latest`) — **STATUS=completed, CONCLUSION=success**  

## 1. Step-by-Step CI Verification

| Step | Name | Status | Conclusion |
|---:|---|---|---|
| 1 | Set up job | completed | **success** |
| 2 | Checkout repository | completed | **success** |
| 3 | Reproducible 3-Stage Self-Hosting Bootstrap (from verified Stage 0 seed) | completed | **success** |
| 4 | Run M96 Unified Native Compiler & Parity Tests | completed | **success** |
| 5 | Run M95 Production IR-to-Native & Linker Tests | completed | **success** |
| 6 | Run M94 Native Backend, RegAlloc, Linker & Incremental Tests | completed | **success** |
| 7 | Run M92 Native Language Regression | completed | **success** |
| 8 | Run QNMF Scientific & Multi-Seed Verification | completed | **success** |
| 9 | Complete job | completed | **success** |

## 2. Comparison vs Prior Failing Run (`46855879614`)
- Prior run `46855879614` failed at Step 3 (`Verify native compiler seed binary` -> `Missing bin/qyn_native.exe`) and skipped Steps 4–8.
- Run `46862016854` executed and passed all 9 steps from a fresh GitHub Actions checkout with zero skipped test steps.

**Status:** **PASS**
