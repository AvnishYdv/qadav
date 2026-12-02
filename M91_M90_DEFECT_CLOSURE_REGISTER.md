# QADAV (.ydv) — M90 DEFECT CLOSURE REGISTER (M91)

| ID | M90 Problem | Severity | Root Cause | Fix Applied in M91 | Test | Status |
|---|---|---|---|---|---|---|
| **DEF-01** | `examples/agke_tamper.ydv` failed under `qyn_native.exe` (`code=100` / unsupported syntax) | **P1** | `qyn_lex` lacked `⟨`/`⟩`/`⟬`/`⟭`; `qyn_native.ydv` lacked `ethical_boundary`, `reasoning_chain`, `tensor<T>[R,C]`, `@gpu gpu_matmul`, and `0xDEADBEEF` fail-stop | Added lexer tokens, parser/codegen, `stub_matmul`, and `INV-AGKE-4` `ExitProcess(0xDEADBEEF)` | `scripts/test_m90_agke.ps1` (`7/7 PASS`) | **CLOSED** |
| **DEF-02** | `corrupt_pcc` ignored `field -> N` and always corrupted field 1 (`+8`) | **P1** | Hardcoded `[rcx+8]` XOR in `qyn_try_parse_patent_stmt` | Clamped `rax` to `1..3` and XORed `[rcx + rax*8]` | `scripts/test_m91_tensor_matmul.ps1` (`pcc_v2=0, pcc_v3=0`) | **CLOSED** |
| **DEF-03** | `test_p17_ecosystem.ps1` stack-frame cap returned `code=3` instead of `code=18` | **P1** | `qyn_parse_stmt` hardcoded `yield 3` when `qyn_sym_declare < 0` | Changed to `yield ctx_get_u64(ctx, 64)` | `scripts/test_p17_ecosystem.ps1` (`stack_cap_neg_rc=18`) | **CLOSED** |
| **DEF-04** | `qyn_native.ydv` compiler hits token limit (~32,768 tokens) if bloated | **P2** | Token/table layout in M90 binary | Refactored helpers (`qyn_ld_s`, `qyn_st_f`, `qyn_ld_f`, `qyn_e2`, `qyn_cur_is`) to stay within budget | 4-stage bootstrap `MATCH=True` | **MITIGATED** |
| **DEF-05** | `elf_emitter.ydv` & `macho_emitter.ydv` emit headers only | **P2** | No `.text`/reloc lowering in ELF/Mach-O modules | Documented honestly as `STUB` in M91 backend & parity matrices | Code inspection (`elf_emitter.ydv:93-121`) | **OPEN (STUB)** |
| **DEF-06** | Host SDKs missing (`clang` `libcmt.lib`, `dotnet` SDK, `javac`) | **P2** | External host environment lacks MSVC CRT, .NET SDK, JDK | Verified live; marked `BLOCKED` | `clang`, `dotnet --list-sdks`, `javac` | **BLOCKED** |
