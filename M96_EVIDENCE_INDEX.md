# M96 Evidence Index

**Milestone:** M96 — Unified Native Compiler, Complete Language Feature Parity & Self-Hosted Execution  
**Weighted Ecosystem Score:** `95.95%` (`+0.40%` over M95 `95.55%`, `+7.40%` cumulative over P16 `88.55%`)  

## 1. Modified & Added Files
- `compiler/qyn_native.ydv` — Default unified IR routing, `--legacy-emitter`, `<<`/`>>`/`!=`/`<=`/`>=`/`break`/`continue` IR lowering, `_qyn_is_ir_compatible` 2-byte prefix fix, `--incremental` cache parity (`inc_ctx+16048 = 2`), dead `qyn_fn_ir_*` stub removal.
- `compiler/qyn_regalloc.ydv` — Dynamic 16-byte-aligned stack frame (`<= 1 MiB` `-2` guard), `ARG_SET`/`CALL` scratch moved to `[rsp+160]`.
- `compiler/qyn_linker.ydv` — `.bss` (`0xC0000080`) section merging, `data_tot` fix in `sec_ex[24]`, `_lnk_memcpy` deduplication.
- `bin/qyn_native.exe` — 3-stage bootstrapped binary (`SHA256=3E66AB39C91A89941216BD5D310C0728246E36530780D1F4ACCFAFB87D5EB515`).
- `scripts/test_m96_unified_compiler.ps1` — 6-test M96 unified compiler, 50-var spill, 2KB `ALLOCA`, `code=24`, malformed input, and `.bss` linker suite.
- `Makefile` & `.github/workflows/ci.yml` — Integrated `test-m96`.
- `docs/PROGRESS_LEDGER.md` — Appended M96 score (`95.95%`) while preserving M88–M95 history.

## 2. M96 Report Suite (12/12 Files)
1. `M96_BASELINE_FORENSIC_AUDIT.md`
2. `M96_LANGUAGE_FEATURE_PARITY_MATRIX.md`
3. `M96_UNIFIED_IR_BACKEND_REPORT.md`
4. `M96_REGISTER_ALLOCATOR_STRESS_REPORT.md`
5. `M96_NATIVE_CODEGEN_COVERAGE.md`
6. `M96_COFF_LINKER_VALIDATION.md`
7. `M96_BACKEND_DIFFERENTIAL_REPORT.md`
8. `M96_BOOTSTRAP_VERIFICATION.md`
9. `M96_DEPENDENCY_INDEPENDENCE_AUDIT.md`
10. `M96_PERFORMANCE_REPORT.md`
11. `M96_SECURITY_REGRESSION_REPORT.md`
12. `M96_EVIDENCE_INDEX.md`
