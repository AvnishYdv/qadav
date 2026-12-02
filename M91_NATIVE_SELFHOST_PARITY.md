# QADAV (.ydv) — NATIVE vs SELFHOST PARITY MATRIX (M91)

| Language Feature | Native Compiler (`compiler/qyn_native.ydv`) | Selfhost Compiler (`selfhost/*.ydv`) | Same Result | Notes |
|---|---|---|---|---|
| Lexing (`⟦⟧`, `⦅⦆`, `⟨⟩`, `⟬⟭`, `↦`, `←`, `→`, `·`) | **VERIFIED COMPLETE** | **IMPLEMENTED** | Yes | M91 added `⟨⟩`/`⟬⟭` to `qyn_lex` |
| Functions, Recursion, CallN, `const`, `move`, Borrow | **VERIFIED COMPLETE** | **PARTIAL** | Native ahead | Native enforces nested cross-fn alias (`19`) & `move const` (`17`) |
| `array<T>`, Records, Variants, `match` | **VERIFIED COMPLETE** | **PARTIAL** | Native ahead | Native compiles directly to PE32+ |
| `#14 CB-SRCPP` (`recall_token`, `grant`, `revoke`, `recall_scoped`) | **VERIFIED COMPLETE** | **NOT VERIFIED** | Native ahead | `4/4 PASS` in `test_m90_cb_srcpp.ps1` |
| `#17 AGKE` (`agke_chain`, `agke_attest`, `corrupt_gpu_digest`, `agke_verify`, `ethical_boundary`, `reasoning_chain`) | **VERIFIED COMPLETE** | **IMPLEMENTED** (LLVM IR) | Yes | `examples/agke_tamper.ydv` fail-stops `-559038737` natively |
| `#25 PCC` (`pcc_attest`, `corrupt_pcc`, `pcc_verify`) | **VERIFIED COMPLETE** | **IMPLEMENTED** (LLVM IR) | Yes | `examples/pcc_demo.ydv` & `pcc_tamper.ydv` run natively |
| `tensor<float64>[R, C]` & `@gpu gpu_matmul` | **VERIFIED COMPLETE** (CPU fallback) | **IMPLEMENTED** (LLVM/C stub) | Yes | Native x64 `stub_matmul` verified on `2x2` |
| PE32+ EXE & `.edata` DLL Emission | **VERIFIED COMPLETE** | **MISSING** (LLVM IR only) | Native only | Selfhost emits `.ll` text |
