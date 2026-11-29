using module .\x86_instruction_encoder.psm1
using module .\pe_serializer.psm1

# Qadav Native Compiler Backend Engine: AST Lowering, Instruction Selection & Code Generator
# Translates parsed Qadav processes, statements, expressions into x86-64 machine instructions.
# Supports multi-function programs, Win64 ABI calling convention, and cross-module calls.
# Uses ASCII Unicode escapes for robust cross-platform parsing on Windows PowerShell.

class QadavNativeCompiler {
    [hashtable]$VariableOffsets = @{} # var_name -> stack displacement from RBP
    [int]$NextStackDisp = 8           # stack offsets: 8, 16, 24, 32...
    [System.Collections.Generic.List[byte]]$ByteCode = [System.Collections.Generic.List[byte]]::new()
    [hashtable]$Labels = @{}          # label_name -> byte offset in ByteCode
    [System.Collections.Generic.List[hashtable]]$Fixups = [System.Collections.Generic.List[hashtable]]::new() # fixup patches
    [string]$CurrentProc = ""

    [string]$CurrentStmt = ""

    [void]Reset() {
        $this.VariableOffsets.Clear()
        $this.NextStackDisp = 8
        $this.ByteCode.Clear()
        $this.Labels.Clear()
        $this.Fixups.Clear()
        $this.CurrentProc = ""
        $this.CurrentStmt = ""
    }

    [int]GetOrAllocVar([string]$name) {
        if (-not $this.VariableOffsets.ContainsKey($name)) {
            $disp = $this.NextStackDisp
            $this.VariableOffsets[$name] = $disp
            $this.NextStackDisp += 8
            return $disp
        }
        return $this.VariableOffsets[$name]
    }

    [void]EmitBytes([byte[]]$bytes) {
        $this.ByteCode.AddRange($bytes)
    }

    [void]EmitLabel([string]$name) {
        $this.Labels[$name] = $this.ByteCode.Count
    }

    [void]EmitJmp([string]$targetLabel) {
        $offset = $this.ByteCode.Count
        $this.EmitBytes([X86Encoder]::JmpRel32(0))
        $this.Fixups.Add(@{
                Type           = "JMP"
                SourceOffset   = $offset + 1
                InstructionEnd = $offset + 5
                TargetLabel    = $targetLabel
            })
    }

    [void]EmitJcc([int]$condCode, [string]$targetLabel) {
        $offset = $this.ByteCode.Count
        $this.EmitBytes([X86Encoder]::JccRel32($condCode, 0))
        $this.Fixups.Add(@{
                Type           = "JCC"
                SourceOffset   = $offset + 2
                InstructionEnd = $offset + 6
                TargetLabel    = $targetLabel
            })
    }

    [void]EmitCall([string]$targetLabel) {
        $offset = $this.ByteCode.Count
        $this.EmitBytes([X86Encoder]::CallRel32(0))
        $this.Fixups.Add(@{
                Type           = "CALL"
                SourceOffset   = $offset + 1
                InstructionEnd = $offset + 5
                TargetLabel    = $targetLabel
            })
    }

    [void]ResolveFixups() {
        foreach ($f in $this.Fixups) {
            $labelName = $f.TargetLabel
            if (-not $this.Labels.ContainsKey($labelName)) {
                throw "Assembler Error: Undefined label '$labelName'"
            }
            $targetOffset = $this.Labels[$labelName]
            $disp32 = [int32]($targetOffset - $f.InstructionEnd)
            $dispBytes = [System.BitConverter]::GetBytes($disp32)
            for ($i = 0; $i -lt 4; $i++) {
                $this.ByteCode[$f.SourceOffset + $i] = $dispBytes[$i]
            }
        }
    }

    [bool]CanStripParens([string]$s) {
        if (-not ($s.StartsWith("(") -and $s.EndsWith(")"))) {
            return $false
        }
        $depth = 0
        for ($i = 0; $i -lt ($s.Length - 1); $i++) {
            $ch = $s[$i]
            if ($ch -eq '(') { $depth++ }
            elseif ($ch -eq ')') {
                $depth--
                if ($depth -eq 0) { return $false }
            }
        }
        return ($depth -eq 1)
    }

    [hashtable]FindTopLevelOp([string]$s, [string[]]$ops) {
        $depth = 0
        for ($i = $s.Length - 1; $i -ge 0; $i--) {
            $ch = $s[$i]
            if ($ch -eq ')') { $depth++ }
            elseif ($ch -eq '(') { $depth-- }
            elseif ($depth -eq 0) {
                foreach ($op in $ops) {
                    if ($i -ge ($op.Length - 1)) {
                        $start = $i - $op.Length + 1
                        $sub = $s.Substring($start, $op.Length)
                        if ($sub -eq $op) {
                            if ($start -eq 0 -and ($op -eq "-" -or $op -eq "+" -or $op -eq [string][char]0x2296 -or $op -eq [string][char]0x2295)) {
                                continue
                            }
                            return @{ Index = $start; Op = $op }
                        }
                    }
                }
            }
        }
        return $null
    }

    [void]LowerExpr([string]$expr) {
        $expr = $expr.Trim()
        
        while ($this.CanStripParens($expr)) {
            $expr = $expr.Substring(1, $expr.Length - 2).Trim()
        }

        # Level 1 operators: ⊕ (\u2295), ⊖ (\u2296), +, -
        $opAdd = [string][char]0x2295
        $opSub = [string][char]0x2296
        $opMul = [string][char]0x2297
        $opDiv = [string][char]0x2298

        $opMatch = $this.FindTopLevelOp($expr, @($opAdd, $opSub, "+", "-"))
        # Level 2 operators: ⊗ (\u2297), ⊘ (\u2298), *, /
        if ($null -eq $opMatch) {
            $opMatch = $this.FindTopLevelOp($expr, @($opMul, $opDiv, "*", "/"))
        }

        if ($null -ne $opMatch) {
            $idx = [int]$opMatch.Index
            $op = [string]$opMatch.Op
            $leftStr = $expr.Substring(0, $idx).Trim()
            $rightStr = $expr.Substring($idx + $op.Length).Trim()

            $this.LowerExpr($leftStr)
            $this.EmitBytes([X86Encoder]::PushReg([X86Encoder]::RAX))

            $this.LowerExpr($rightStr)
            $this.EmitBytes([X86Encoder]::PopReg([X86Encoder]::R11))

            if ($op -eq $opAdd -or $op -eq "+") {
                $this.EmitBytes([X86Encoder]::AddRegReg([X86Encoder]::RAX, [X86Encoder]::R11))
            }
            elseif ($op -eq $opSub -or $op -eq "-") {
                $this.EmitBytes([X86Encoder]::MovRegReg([X86Encoder]::R10, [X86Encoder]::R11))
                $this.EmitBytes([X86Encoder]::SubRegReg([X86Encoder]::R10, [X86Encoder]::RAX))
                $this.EmitBytes([X86Encoder]::MovRegReg([X86Encoder]::RAX, [X86Encoder]::R10))
            }
            elseif ($op -eq $opMul -or $op -eq "*") {
                $this.EmitBytes([X86Encoder]::ImulRegReg([X86Encoder]::RAX, [X86Encoder]::R11))
            }
            elseif ($op -eq $opDiv -or $op -eq "/") {
                $this.EmitBytes([X86Encoder]::MovRegReg([X86Encoder]::R10, [X86Encoder]::RAX))
                $this.EmitBytes([X86Encoder]::MovRegReg([X86Encoder]::RAX, [X86Encoder]::R11))
                $this.EmitBytes([X86Encoder]::IdivReg([X86Encoder]::R10))
            }
            return
        }

        # Function Call: func(arg1, arg2) or func⸨arg1 ⸴ arg2⸩
        if ($expr -match '^([a-zA-Z_][a-zA-Z0-9_]*)\s*[^\w\s](.*)[^\w\s]$') {
            $funcName = $Matches[1]
            $argsStr = $Matches[2].Trim()
            $argList = @()
            if ($argsStr.Length -gt 0) {
                $argList = @($argsStr -split '[\u2E34\u2E14,]' | ForEach-Object { $_.Trim() } | Where-Object { $_.Length -gt 0 })
            }

            for ($a = 0; $a -lt $argList.Count; $a++) {
                $this.LowerExpr($argList[$a])
                $this.EmitBytes([X86Encoder]::PushReg([X86Encoder]::RAX))
            }
            for ($a = $argList.Count - 1; $a -ge 0; $a--) {
                switch ($a) {
                    0 { $this.EmitBytes([X86Encoder]::PopReg([X86Encoder]::RCX)) }
                    1 { $this.EmitBytes([X86Encoder]::PopReg([X86Encoder]::RDX)) }
                    2 { $this.EmitBytes([X86Encoder]::PopReg([X86Encoder]::R8)) }
                    3 { $this.EmitBytes([X86Encoder]::PopReg([X86Encoder]::R9)) }
                    default { $this.EmitBytes([X86Encoder]::PopReg([X86Encoder]::RAX)) }
                }
            }

            $this.EmitCall($funcName)
            return
        }

        # Integer literal
        if ($expr -match '^-?\d+$') {
            $val = [int64]$expr
            $this.EmitBytes([X86Encoder]::MovRegImm64([X86Encoder]::RAX, $val))
            return
        }

        # Variable lookup
        if ($expr -match '^[a-zA-Z_][a-zA-Z0-9_]*$') {
            if (-not $this.VariableOffsets.ContainsKey($expr)) {
                throw "Semantic Error: Undeclared variable '$expr' (proc: $($this.CurrentProc)) in statement '$($this.CurrentStmt)'"
            }
            $disp = $this.VariableOffsets[$expr]
            $this.EmitBytes([X86Encoder]::MovRegMem([X86Encoder]::RAX, $disp))
            return
        }

        throw "Compiler Error: Unsupported expression syntax '$expr' in '$($this.CurrentStmt)'"
    }

    [int]LowerCond([string]$condStr) {
        $condStr = $condStr.Trim()
        $cEq = [string][char]0x2261
        $cNe = [string][char]0x2260
        $cLt = [string][char]0x227A
        $cGt = [string][char]0x227B
        $cLe = [string][char]0x2264
        $cLe2 = [string][char]0x227C
        $cGe1 = [string][char]0x227D
        $cGe2 = [string][char]0x2265

        $compOps = @($cEq, $cNe, $cLt, $cGt, $cLe, $cLe2, $cGe1, $cGe2, "==", "!=", "<", ">", "<=", ">=")
        $opMatch = $this.FindTopLevelOp($condStr, $compOps)
        if ($null -ne $opMatch) {
            $idx = [int]$opMatch.Index
            $op = [string]$opMatch.Op
            $leftStr = $condStr.Substring(0, $idx).Trim()
            $rightStr = $condStr.Substring($idx + $op.Length).Trim()

            $this.LowerExpr($leftStr)
            $this.EmitBytes([X86Encoder]::PushReg([X86Encoder]::RAX))

            $this.LowerExpr($rightStr)
            $this.EmitBytes([X86Encoder]::PopReg([X86Encoder]::R10))

            $this.EmitBytes([X86Encoder]::CmpRegReg([X86Encoder]::R10, [X86Encoder]::RAX))

            if ($op -eq $cEq -or $op -eq "==") { return [X86Encoder]::COND_NE }
            if ($op -eq $cNe -or $op -eq "!=") { return [X86Encoder]::COND_E }
            if ($op -eq $cLt -or $op -eq "<") { return [X86Encoder]::COND_GE }
            if ($op -eq $cGt -or $op -eq ">") { return [X86Encoder]::COND_LE }
            if ($op -eq $cLe -or $op -eq $cLe2 -or $op -eq "<=") { return [X86Encoder]::COND_G }
            if ($op -eq $cGe1 -or $op -eq $cGe2 -or $op -eq ">=") { return [X86Encoder]::COND_L }
        }
        throw "Compiler Error: Unsupported condition format '$condStr'"
    }

    # Recursive helper to compile a list of statements
    [void]CompileStatements([System.Collections.Generic.List[string]]$stmtLines, [string]$procName, [ref]$labelCounter) {
        $idx = 0
        while ($idx -lt $stmtLines.Count) {
            $sLine = $stmtLines[$idx]
            $idx++
            $this.CurrentStmt = $sLine

            if ($sLine.Length -eq 0 -or $sLine -match '^[\u27E6\u27E7{}]+$') { continue }

            # Emit log statement: emit expr ·
            if ($sLine -match '^emit\s+') { continue }

            # Variable declaration: int64 x ↦ expr ·
            if ($sLine -match 'int64\s+([a-zA-Z_][a-zA-Z0-9_]*)\s*[\u21A6=]\s*(.+?)\s*[\u00B7;]') {
                $varName = $Matches[1]
                $expr = $Matches[2]
                $disp = $this.GetOrAllocVar($varName)
                $this.LowerExpr($expr)
                $this.EmitBytes([X86Encoder]::MovMemReg($disp, [X86Encoder]::RAX))
                continue
            }

            # Variable assignment: x ← expr ·
            if ($sLine -match '([a-zA-Z_][a-zA-Z0-9_]*)\s*[\u2190=]\s*(.+?)\s*[\u00B7;]') {
                $varName = $Matches[1]
                $expr = $Matches[2]
                if (-not $this.VariableOffsets.ContainsKey($varName)) {
                    throw "Semantic Error: Assignment to undeclared variable '$varName'"
                }
                $disp = $this.VariableOffsets[$varName]
                $this.LowerExpr($expr)
                $this.EmitBytes([X86Encoder]::MovMemReg($disp, [X86Encoder]::RAX))
                continue
            }

            # Return statement: yield expr ·
            if ($sLine -match 'yield\s+(.+?)\s*[\u00B7;]') {
                $expr = $Matches[1]
                $this.LowerExpr($expr)
                
                if ($procName -eq "main") {
                    $this.EmitBytes([X86Encoder]::MovRegReg([X86Encoder]::RCX, [X86Encoder]::RAX))
                    $callRva = 0x1000 + $this.ByteCode.Count
                    $disp32 = [int32](0x2048 - ($callRva + 6))
                    $this.EmitBytes([X86Encoder]::CallIndirectRip($disp32))
                    $this.EmitBytes([X86Encoder]::Epilogue())
                }
                else {
                    $this.EmitBytes([X86Encoder]::Epilogue())
                }
                continue
            }

            # Conditional: when cond ⟦
            if ($sLine -match 'when\s+(.+?)\s*[\u27E6{]') {
                $condStr = $Matches[1]
                $currentCounter = $labelCounter.Value
                $labelCounter.Value = $currentCounter + 1
                $endLabel = "when_end_$currentCounter"

                # Short-circuit evaluation for compound AND conditions (cond1 ∧ cond2)
                $subConds = $condStr -split '\s+[\u2227&]\s+'
                foreach ($sub in $subConds) {
                    $invertCond = $this.LowerCond($sub.Trim())
                    $this.EmitJcc($invertCond, $endLabel)
                }

                # Collect inner statements until matching block end
                $innerStmts = [System.Collections.Generic.List[string]]::new()
                $innerDepth = 1
                while ($idx -lt $stmtLines.Count) {
                    $l = $stmtLines[$idx]
                    $idx++
                    if ($l -match '[\u27E6{]') { $innerDepth++ }
                    if ($l -match '[\u27E7}]') {
                        $innerDepth--
                        if ($innerDepth -le 0) { break }
                    }
                    $innerStmts.Add($l)
                }

                $this.CompileStatements($innerStmts, $procName, $labelCounter)
                $this.EmitLabel($endLabel)
                continue
            }

            # Loop: cycle cond ⟦
            if ($sLine -match 'cycle\s+(.+?)\s*[\u27E6{]') {
                $condStr = $Matches[1]
                $currentCounter = $labelCounter.Value
                $labelCounter.Value = $currentCounter + 1
                $startLabel = "cycle_start_$currentCounter"
                $endLabel = "cycle_end_$currentCounter"

                $this.EmitLabel($startLabel)
                # Short-circuit evaluation for compound loop conditions
                $subConds = $condStr -split '\s+[\u2227&]\s+'
                foreach ($sub in $subConds) {
                    $invertCond = $this.LowerCond($sub.Trim())
                    $this.EmitJcc($invertCond, $endLabel)
                }

                # Collect inner statements until matching block end
                $innerStmts = [System.Collections.Generic.List[string]]::new()
                $innerDepth = 1
                while ($idx -lt $stmtLines.Count) {
                    $l = $stmtLines[$idx]
                    $idx++
                    if ($l -match '[\u27E6{]') { $innerDepth++ }
                    if ($l -match '[\u27E7}]') {
                        $innerDepth--
                        if ($innerDepth -le 0) { break }
                    }
                    $innerStmts.Add($l)
                }

                $this.CompileStatements($innerStmts, $procName, $labelCounter)
                $this.EmitJmp($startLabel)
                $this.EmitLabel($endLabel)
                continue
            }

            throw "Compiler Syntax Error: Unrecognized statement '$sLine'"
        }
    }

    [byte[]]CompileSource([string]$sourceCode) {
        $this.Reset()
        $globalLabelCounter = 1

        # Emit entry jump to main at start of code section
        $this.EmitJmp("main")

        $cMidDot = [string][char]0x00B7
        $normalized = $sourceCode.Replace($cMidDot, "$cMidDot`n").Replace(";", ";`n")
        $rawLines = $normalized -split "`r?`n"
        $lines = [System.Collections.Generic.List[string]]::new()
        foreach ($l in $rawLines) {
            $t = $l.Trim()
            if ($t.Length -gt 0 -and (-not $t.StartsWith("//"))) {
                $lines.Add($t)
            }
        }

        # Multi-process parser
        $i = 0
        while ($i -lt $lines.Count) {
            $line = $lines[$i]
            $i++

            if ($line -match '^\s*process\s+([a-zA-Z0-9_]+)') {
                $procName = $Matches[1]
                $paramStr = ""
                if ($line -match 'process\s+[a-zA-Z0-9_]+\s*[\u2E28\u2985(](.*?)[\u2E29\u2986)]\s*(?:->|\u2192)') {
                    $paramStr = $Matches[1].Trim()
                }
                $this.CurrentProc = $procName
                $this.VariableOffsets.Clear()
                $this.NextStackDisp = 8

                $this.EmitLabel($procName)

                $params = @()
                if ($paramStr.Length -gt 0) {
                    $rawParams = $paramStr -split '[\u2E34\u2E14,]'
                    foreach ($rp in $rawParams) {
                        $pTrim = $rp.Trim()
                        if ($pTrim -match 'int64\s+([a-zA-Z0-9_]+)') {
                            $params += $Matches[1]
                        }
                    }
                }

                foreach ($p in $params) {
                    $this.GetOrAllocVar($p) | Out-Null
                }

                # Scan function body for local variables until matching process block end
                $bodyLines = [System.Collections.Generic.List[string]]::new()
                $braceDepth = 1
                while ($i -lt $lines.Count) {
                    $bLine = $lines[$i]
                    $i++
                    if ($bLine -match '[\u27E6{]') { $braceDepth++ }
                    if ($bLine -match '[\u27E7}]') {
                        $braceDepth--
                        if ($braceDepth -le 0) { break }
                    }
                    if ($bLine -match 'int64\s+([a-zA-Z_][a-zA-Z0-9_]*)\s*[\u21A6=]') {
                        $varName = $Matches[1]
                        $this.GetOrAllocVar($varName) | Out-Null
                    }
                    $bodyLines.Add($bLine)
                }

                $frameSize = $this.NextStackDisp + 16
                $this.EmitBytes([X86Encoder]::Prologue($frameSize))

                for ($pIdx = 0; $pIdx -lt $params.Count; $pIdx++) {
                    $pName = $params[$pIdx]
                    $disp = $this.VariableOffsets[$pName]
                    switch ($pIdx) {
                        0 { $this.EmitBytes([X86Encoder]::MovMemReg($disp, [X86Encoder]::RCX)) }
                        1 { $this.EmitBytes([X86Encoder]::MovMemReg($disp, [X86Encoder]::RDX)) }
                        2 { $this.EmitBytes([X86Encoder]::MovMemReg($disp, [X86Encoder]::R8)) }
                        3 { $this.EmitBytes([X86Encoder]::MovMemReg($disp, [X86Encoder]::R9)) }
                    }
                }

                $lblCounterRef = [ref]$globalLabelCounter
                $this.CompileStatements($bodyLines, $procName, $lblCounterRef)
                continue
            }
        }

        $this.ResolveFixups()
        return $this.ByteCode.ToArray()
    }

    [void]CompileFile([string]$srcPath, [string]$outExePath) {
        if (-not (Test-Path $srcPath)) {
            throw "Compiler Error: Source file '$srcPath' not found"
        }
        $source = [System.IO.File]::ReadAllText((Resolve-Path $srcPath), [System.Text.Encoding]::UTF8)
        $machineCode = $this.CompileSource($source)
        [PESerializer]::SerializeStandalonePE($outExePath, $machineCode)
    }
}