# M96 Security & Regression Report

**Milestone:** M96  

## 1. Security & Safety Checks
1. **Explicit `code=24` Rejection (No Silent Fallback):** `--ir-backend` on unsupported constructs returns `code=24` and emits no PE (`test_m96` TEST 2).
2. **Dynamic Stack-Frame Overflow Guard (`-2`):** `ir_codegen_x64` rejects frames `> 1,048,576` bytes with `rc=-2` (`test_m96` TEST 4).
3. **Malformed Source Rejection:** Syntax errors fail with `rc=2` without emitting a PE (`test_m96` TEST 5).
4. **Mutable Alias Enforcement (`code=19`):** Re-verified in `test_m94` TEST 6 and `test_m88` TEST 1.
5. **Division-by-Zero Hardware Trap (`0xC0000094`):** Re-verified in `test_m95` TEST 3 (`div0=-1073741676`).
6. **COFF Linker Bounds & Error Codes (`-1..-4`):** Re-verified in `test_m94` TEST 4 and `test_m95` TEST 4.

## 2. Full Regression Suite Results (Post-Final-Edit)
- `scripts/test_m96_unified_compiler.ps1`: **6/6 PASS** (`RC=0`)
- `scripts/test_m95_production_backend.ps1`: **4/4 PASS** (`RC=0`)
- `scripts/test_m94_native_backend.ps1`: **6/6 PASS** (`RC=0`)
- `scripts/test_m92_language.ps1`: **15/15 PASS** (`RC=0`)
- `scripts/test_m91_tensor_matmul.ps1`: **4/4 PASS** (`RC=0`)
- `scripts/test_m90_agke.ps1`: **7/7 PASS** (`RC=0`)
- `scripts/test_m90_cb_srcpp.ps1`: **4/4 PASS** (`RC=0`)
- `scripts/test_m90_modules.ps1`: **10/10 PASS** (`RC=0`)
- `scripts/test_m90_pcc.ps1`: **8/8 PASS** (`RC=0`)
- `scripts/test_m88_completion.ps1`: **PASS** (`RC=0`)
- `scripts/test_p17_ecosystem.ps1`: **PASS** (`RC=0`)
- `scripts/verify_qnmf_finite_difference.ps1`: **PASS** (`rel_err=3.9058e-11`, `RC=0`)
- `scripts/test_p13_qnmf_dynamic_slots.ps1`: **PASS** (`RC=0`)
- `scripts/test_p14_qnmf_advanced.ps1`: **PASS** (`RC=0`)
- `scripts/benchmark_qnmf_fair_controlled.ps1`: **PASS** (`RC=0`)
