# compiler/x86_instruction_encoder.psm1
# Qadav Native Compiler Backend: Structured x86-64 Instruction Encoder
# Implements Win64 ABI-compliant machine code encoding with explicit operands.

class X86Encoder {
    # Register definitions (AMD64 64-bit integer registers)
    static [int]$RAX = 0
    static [int]$RCX = 1
    static [int]$RDX = 2
    static [int]$RBX = 3
    static [int]$RSP = 4
    static [int]$RBP = 5
    static [int]$RSI = 6
    static [int]$RDI = 7
    static [int]$R8  = 8
    static [int]$R9  = 9
    static [int]$R10 = 10
    static [int]$R11 = 11
    static [int]$R12 = 12
    static [int]$R13 = 13
    static [int]$R14 = 14
    static [int]$R15 = 15

    # Condition codes for Jcc (0x0F 0x80+cond)
    static [int]$COND_O  = 0x0 # Overflow
    static [int]$COND_NO = 0x1
    static [int]$COND_B  = 0x2 # Below (unsigned <)
    static [int]$COND_AE = 0x3 # Above/Equal (unsigned >=)
    static [int]$COND_E  = 0x4 # Equal (==)
    static [int]$COND_NE = 0x5 # Not Equal (!=)
    static [int]$COND_BE = 0x6 # Below/Equal (unsigned <=)
    static [int]$COND_A  = 0x7 # Above (unsigned >)
    static [int]$COND_S  = 0x8 # Sign
    static [int]$COND_NS = 0x9
    static [int]$COND_L  = 0xC # Less (signed <)
    static [int]$COND_GE = 0xD # Greater/Equal (signed >=)
    static [int]$COND_LE = 0xE # Less/Equal (signed <=)
    static [int]$COND_G  = 0xF # Greater (signed >)

    # Function Prologue: push rbp; mov rbp, rsp; sub rsp, frameSize
    static [byte[]] Prologue([int]$frameSize) {
        $bytes = [System.Collections.Generic.List[byte]]::new()
        $bytes.Add(0x55) # push rbp
        $bytes.AddRange([byte[]]@(0x48, 0x89, 0xE5)) # mov rbp, rsp
        if ($frameSize -gt 0) {
            # Align frame size to 16 bytes for Win64 ABI
            $aligned = [Math]::Ceiling($frameSize / 16.0) * 16
            $bytes.AddRange([byte[]]@(0x48, 0x81, 0xEC)) # sub rsp, imm32
            $bytes.AddRange([System.BitConverter]::GetBytes([int32]$aligned))
        }
        return $bytes.ToArray()
    }

    # Function Epilogue: mov rsp, rbp; pop rbp; ret
    static [byte[]] Epilogue() {
        return [byte[]]@(
            0x48, 0x89, 0xEC, # mov rsp, rbp
            0x5D,             # pop rbp
            0xC3              # ret
        )
    }

    # mov reg, imm64 (0x48 0xB8+reg imm64)
    static [byte[]] MovRegImm64([int]$reg, [int64]$imm64) {
        $bytes = [System.Collections.Generic.List[byte]]::new()
        if ($reg -lt 8) {
            $bytes.Add(0x48) # REX.W
            $bytes.Add([byte](0xB8 + $reg))
        } else {
            $bytes.Add(0x49) # REX.WB
            $bytes.Add([byte](0xB8 + ($reg - 8)))
        }
        $bytes.AddRange([System.BitConverter]::GetBytes($imm64))
        return $bytes.ToArray()
    }

    # mov [rbp - disp32], reg
    static [byte[]] MovMemReg([int]$disp32, [int]$reg) {
        $bytes = [System.Collections.Generic.List[byte]]::new()
        if ($reg -lt 8) {
            $bytes.Add(0x48) # REX.W
        } else {
            $bytes.Add(0x4C) # REX.WR
        }
        $bytes.Add(0x89) # mov r/m64, r64
        $r = $reg % 8
        $modrm = [byte](0x85 + ($r * 8)) # Mod=10 (disp32), R/M=101 (RBP)
        $bytes.Add($modrm)
        $negDisp = [int32](0 - $disp32)
        $bytes.AddRange([System.BitConverter]::GetBytes($negDisp))
        return $bytes.ToArray()
    }

    # mov reg, [rbp - disp32]
    static [byte[]] MovRegMem([int]$reg, [int]$disp32) {
        $bytes = [System.Collections.Generic.List[byte]]::new()
        if ($reg -lt 8) {
            $bytes.Add(0x48)
        } else {
            $bytes.Add(0x4C)
        }
        $bytes.Add(0x8B) # mov r64, r/m64
        $r = $reg % 8
        $modrm = [byte](0x85 + ($r * 8))
        $bytes.Add($modrm)
        $negDisp = [int32](0 - $disp32)
        $bytes.AddRange([System.BitConverter]::GetBytes($negDisp))
        return $bytes.ToArray()
    }

    # mov dst, src
    static [byte[]] MovRegReg([int]$dst, [int]$src) {
        $bytes = [System.Collections.Generic.List[byte]]::new()
        $rex = 0x48
        if ($src -ge 8) { $rex += 4 }
        if ($dst -ge 8) { $rex += 1 }
        $bytes.Add([byte]$rex)
        $bytes.Add(0x89)
        $s = $src % 8
        $d = $dst % 8
        $modrm = [byte](0xC0 + ($s * 8) + $d)
        $bytes.Add($modrm)
        return $bytes.ToArray()
    }

    # add dst, src (dst += src)
    static [byte[]] AddRegReg([int]$dst, [int]$src) {
        $bytes = [System.Collections.Generic.List[byte]]::new()
        $rex = 0x48
        if ($src -ge 8) { $rex += 4 }
        if ($dst -ge 8) { $rex += 1 }
        $bytes.Add([byte]$rex)
        $bytes.Add(0x01) # add r/m64, r64
        $s = $src % 8
        $d = $dst % 8
        $bytes.Add([byte](0xC0 + ($s * 8) + $d))
        return $bytes.ToArray()
    }

    # sub dst, src (dst -= src)
    static [byte[]] SubRegReg([int]$dst, [int]$src) {
        $bytes = [System.Collections.Generic.List[byte]]::new()
        $rex = 0x48
        if ($src -ge 8) { $rex += 4 }
        if ($dst -ge 8) { $rex += 1 }
        $bytes.Add([byte]$rex)
        $bytes.Add(0x29) # sub r/m64, r64
        $s = $src % 8
        $d = $dst % 8
        $bytes.Add([byte](0xC0 + ($s * 8) + $d))
        return $bytes.ToArray()
    }

    # imul dst, src (dst *= src)
    static [byte[]] ImulRegReg([int]$dst, [int]$src) {
        $bytes = [System.Collections.Generic.List[byte]]::new()
        $rex = 0x48
        if ($dst -ge 8) { $rex += 4 }
        if ($src -ge 8) { $rex += 1 }
        $bytes.Add([byte]$rex)
        $bytes.AddRange([byte[]]@(0x0F, 0xAF)) # imul r64, r/m64
        $d = $dst % 8
        $s = $src % 8
        $bytes.Add([byte](0xC0 + ($d * 8) + $s))
        return $bytes.ToArray()
    }

    # idiv src (divides RDX:RAX by src; RAX = quotient, RDX = remainder)
    static [byte[]] IdivReg([int]$src) {
        $bytes = [System.Collections.Generic.List[byte]]::new()
        # cqo (0x48, 0x99) sign-extends RAX into RDX:RAX
        $bytes.AddRange([byte[]]@(0x48, 0x99))
        $rex = 0x48
        if ($src -ge 8) { $rex += 1 }
        $bytes.Add([byte]$rex)
        $bytes.Add(0xF7)
        $s = $src % 8
        $bytes.Add([byte](0xF8 + $s)) # /7 idiv r/m64
        return $bytes.ToArray()
    }

    # cmp r1, r2
    static [byte[]] CmpRegReg([int]$r1, [int]$r2) {
        $bytes = [System.Collections.Generic.List[byte]]::new()
        $rex = 0x48
        if ($r2 -ge 8) { $rex += 4 }
        if ($r1 -ge 8) { $rex += 1 }
        $bytes.Add([byte]$rex)
        $bytes.Add(0x39) # cmp r/m64, r64
        $r1_low = $r1 % 8
        $r2_low = $r2 % 8
        $bytes.Add([byte](0xC0 + ($r2_low * 8) + $r1_low))
        return $bytes.ToArray()
    }

    # jcc rel32 (0x0F 0x80+cond rel32)
    static [byte[]] JccRel32([int]$condCode, [int]$rel32) {
        $bytes = [System.Collections.Generic.List[byte]]::new()
        $bytes.AddRange([byte[]]@(0x0F, [byte](0x80 + $condCode)))
        $bytes.AddRange([System.BitConverter]::GetBytes([int32]$rel32))
        return $bytes.ToArray()
    }

    # jmp rel32 (0xE9 rel32)
    static [byte[]] JmpRel32([int]$rel32) {
        $bytes = [System.Collections.Generic.List[byte]]::new()
        $bytes.Add(0xE9)
        $bytes.AddRange([System.BitConverter]::GetBytes([int32]$rel32))
        return $bytes.ToArray()
    }

    # call rel32 (0xE8 rel32)
    static [byte[]] CallRel32([int]$rel32) {
        $bytes = [System.Collections.Generic.List[byte]]::new()
        $bytes.Add(0xE8)
        $bytes.AddRange([System.BitConverter]::GetBytes([int32]$rel32))
        return $bytes.ToArray()
    }

    # call [rip + disp32] (0xFF 0x15 disp32) - for Win32 API calls via IAT
    static [byte[]] CallIndirectRip([int]$disp32) {
        $bytes = [System.Collections.Generic.List[byte]]::new()
        $bytes.AddRange([byte[]]@(0xFF, 0x15))
        $bytes.AddRange([System.BitConverter]::GetBytes([int32]$disp32))
        return $bytes.ToArray()
    }

    # push reg
    static [byte[]] PushReg([int]$reg) {
        $bytes = [System.Collections.Generic.List[byte]]::new()
        if ($reg -ge 8) {
            $bytes.Add(0x41) # REX.B
            $bytes.Add([byte](0x50 + ($reg - 8)))
        } else {
            $bytes.Add([byte](0x50 + $reg))
        }
        return $bytes.ToArray()
    }

    # pop reg
    static [byte[]] PopReg([int]$reg) {
        $bytes = [System.Collections.Generic.List[byte]]::new()
        if ($reg -ge 8) {
            $bytes.Add(0x41) # REX.B
            $bytes.Add([byte](0x58 + ($reg - 8)))
        } else {
            $bytes.Add([byte](0x58 + $reg))
        }
        return $bytes.ToArray()
    }
}
