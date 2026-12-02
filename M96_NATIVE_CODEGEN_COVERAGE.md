# M96 Native Codegen Coverage

**Milestone:** M96  
**Target ISA:** x86-64 (Windows x64 ABI)  

| IR Opcode | Mnemonic | M96 Status | Notes |
|---:|---|---|---|
| `1` | `CONST` | Verified | 64-bit `mov r64, imm64` |
| `2` | `MOV` | Verified | Reg-reg / spill-aware `mov` |
| `3` | `ADD` | Verified | `add` |
| `4` | `SUB` | Verified | `sub` |
| `5` | `MUL` | Verified | `imul` |
| `6` | `DIV` | Verified | `cqo; idiv` (div-by-zero trap `0xC0000094` verified) |
| `7` | `MOD` | Verified | `cqo; idiv` (`rdx`) |
| `8` | `AND` | Verified | `and` |
| `9` | `OR` | Verified | `or` |
| `10` | `XOR` | Verified | `xor` (also used for `!=`, `<=`, `>=` inversion) |
| `11` | `SHL` | Verified (M96 UIR) | `shl r64, cl` |
| `12` | `SHR` | Verified (M96 UIR) | `sar r64, cl` |
| `13` | `CMP_LT` | Verified (M96 UIR) | `cmp; setl; movzx` (also `<`, `>`, `<=`, `>=`) |
| `14` | `CMP_EQ` | Verified (M96 UIR) | `cmp; sete; movzx` (also `==`, `!=`) |
| `15` | `LOAD` | Verified | `[rsp + off]` / `[base]` |
| `16` | `STORE` | Verified | `[base] = val` |
| `17` | `ALLOCA` | Verified | Dynamic frame offset (`tot_alloca`), `<= 1 MiB` guard |
| `18` | `CALL` / `ARG_SET` | Verified | Win64 4-reg + stack args (`[rsp+160]` scratch) |
| `19` | `JMP` | Verified (M96 UIR) | Used for `cycle`, `when`, `break`, `continue` |
| `20` | `BR` | Verified | Conditional branch |
| `21` | `RET` | Verified | Dynamic `add rsp, frame_sz` + callee-saved epilogue |
