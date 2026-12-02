# M95 Opcode Coverage Matrix (`compiler/qyn_ir.ydv` & `compiler/qyn_regalloc.ydv`)

| Opcode | Mnemonic | `ir_verify` | `ir_optimize` | `ir_codegen_x64_fn` | Execution Test | Status |
|---:|---|---|---|---|---|---|
| `0` | `NOP` | Valid | DCE target | No-op | `test_m94` | Implemented & Tested |
| `1` | `CONST` | Valid | ConstFold/Prop | `mov r64, imm64` / `mov rax, imm64` | `test_m94`, `test_m95` | Implemented & Tested |
| `2` | `MOV` | Valid | CopyProp/ConstFold | `_emit_load_vreg` -> `_emit_store_vreg` | `test_m95` | Implemented & Tested |
| `3` | `ADD` | Valid | ConstFold/CSE | `add rax, rcx` (`48 01 C8`) | `test_m94`, `test_m95` | Implemented & Tested |
| `4` | `SUB` | Valid | ConstFold/CSE | `sub rax, rcx` (`48 29 C8`) | `test_m95` | Implemented & Tested |
| `5` | `MUL` | Valid | ConstFold/StrengthRed | `imul rax, rcx` (`48 0F AF C1`) | `test_m95` | Implemented & Tested |
| `6` | `DIV` | Valid | ConstFold (`v2!=0`) | `cqo; idiv rcx` (`0xC0000094` on `/0`) | `test_m95` | Implemented & Tested |
| `7` | `MOD` | Valid | ConstFold (`v2!=0`) | `cqo; idiv rcx; mov rax, rdx` | `test_m95` | Implemented & Tested |
| `8` | `AND` | Valid | ConstFold/CSE | `and rax, rcx` (`48 21 C8`) | `test_m95` | Implemented & Tested |
| `9` | `OR` | Valid | ConstFold/CSE | `or rax, rcx` (`48 09 C8`) | `test_m94` | Implemented & Tested |
| `10` | `XOR` | Valid | ConstFold/CSE | `xor rax, rcx` (`48 31 C8`) | `test_m95` | Implemented & Tested |
| `11` | `SHL` | Valid (imm/reg) | ConstFold/CSE | `shl rax, imm8` / `shl rax, cl` | `test_m95` | Implemented & Tested |
| `12` | `SHR` | Valid (imm/reg) | ConstFold/CSE | `shr rax, imm8` / `shr rax, cl` | `test_m95` | Implemented & Tested |
| `13` | `CMP_LT` | Valid | ConstFold/CSE | `cmp rax, rcx; setl al; movzx rax, al` | `test_m95` | Implemented & Tested |
| `14` | `CMP_EQ` | Valid | ConstFold/CSE | `cmp rax, rcx; sete al; movzx rax, al` | `test_m95` | Implemented & Tested |
| `15` | `LOAD` | Valid (`PTR`) | Preserved | `mov rax, [rax]` (`48 8B 00`) | `test_m95` | Implemented & Tested |
| `16` | `STORE` | Valid (`PTR`) | Side-fx preserved | `mov [rax], rcx` (`48 89 08`) | `test_m95` | Implemented & Tested |
| `17` | `ALLOCA` | Valid (`PTR`) | Side-fx preserved | `lea rax, [rbp - alloca_off]` | `test_m95` | Implemented & Tested |
| `18` | `CALL` (`0,1,2`) | Valid | Side-fx preserved | Win64 ABI (`RCX..R9`+stack, 32B shadow, `E8 rel32`) | `test_m95` | Implemented & Tested |
| `19` | `JMP` | Valid (blk bounds) | Side-fx preserved | `jmp rel32` (`E9 disp32`) + backpatch | `test_m95` | Implemented & Tested |
| `20` | `BR_COND` | Valid (blk bounds) | CFG-Simp | `test rax, rax; jnz; jmp` + backpatch | `test_m95` | Implemented & Tested |
| `21` | `RET` | Valid | Side-fx preserved | `ExitProcess` (standalone) or `add rsp,520; pop...; ret` | `test_m94`, `test_m95` | Implemented & Tested |
| `<0 \| >21` | Invalid | Error `1` | — | Explicit `-1` failure | `test_m94` | Implemented & Tested |
