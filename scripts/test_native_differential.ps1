# scripts/test_native_differential.ps1
# Qadav M86: 18-Case Differential Test Suite
# Compares Qadav Native Backend (x86-64 PE32+) against LLVM/Clang Baseline & Semantic Oracle

param(
    [switch]$KeepArtifacts = $false
)

$ErrorActionPreference = "Stop"
$repoRoot = Resolve-Path (Join-Path $PSScriptRoot "..")
$compilerScript = Join-Path $repoRoot "compiler\qyn_native.ps1"
$qynExe = Join-Path $repoRoot "bin\qyn.exe"
$workDir = Join-Path $repoRoot "TMP\differential_tests"

if (-not (Test-Path $workDir)) {
    New-Item -ItemType Directory -Path $workDir -Force | Out-Null
}

$testCases = @(
    @{
        Id = "case01_const"
        Name = "Constant return value"
        Source = @"
process main⸨⸩ → int64 ⟦
    yield 77 ·
⟧
"@
        ExpectedExit = 77
        IsNegative = $false
    },
    @{
        Id = "case02_add"
        Name = "Integer addition (30 + 12 = 42)"
        Source = @"
process main⸨⸩ → int64 ⟦
    int64 a ↦ 30 ·
    int64 b ↦ 12 ·
    int64 c ↦ a ⊕ b ·
    yield c ·
⟧
"@
        ExpectedExit = 42
        IsNegative = $false
    },
    @{
        Id = "case03_sub"
        Name = "Integer subtraction (100 - 35 = 65)"
        Source = @"
process main⸨⸩ → int64 ⟦
    int64 a ↦ 100 ·
    int64 b ↦ 35 ·
    int64 c ↦ a ⊖ b ·
    yield c ·
⟧
"@
        ExpectedExit = 65
        IsNegative = $false
    },
    @{
        Id = "case04_mul"
        Name = "Integer multiplication (12 * 9 = 108)"
        Source = @"
process main⸨⸩ → int64 ⟦
    int64 a ↦ 12 ·
    int64 b ↦ 9 ·
    int64 c ↦ a ⊗ b ·
    yield c ·
⟧
"@
        ExpectedExit = 108
        IsNegative = $false
    },
    @{
        Id = "case05_div"
        Name = "Integer division (100 / 4 = 25)"
        Source = @"
process main⸨⸩ → int64 ⟦
    int64 a ↦ 100 ·
    int64 b ↦ 4 ·
    int64 c ↦ a ⊘ b ·
    yield c ·
⟧
"@
        ExpectedExit = 25
        IsNegative = $false
    },
    @{
        Id = "case06_eq"
        Name = "Equality comparison (x == 50 -> 1)"
        Source = @"
process main⸨⸩ → int64 ⟦
    int64 x ↦ 50 ·
    int64 res ↦ 0 ·
    when x ≡ 50 ⟦
        res ← 1 ·
    ⟧
    yield res ·
⟧
"@
        ExpectedExit = 1
        IsNegative = $false
    },
    @{
        Id = "case07_ne"
        Name = "Non-equality comparison (x != 50 false -> 0)"
        Source = @"
process main⸨⸩ → int64 ⟦
    int64 x ↦ 50 ·
    int64 res ↦ 0 ·
    when x ≠ 50 ⟦
        res ← 1 ·
    ⟧
    yield res ·
⟧
"@
        ExpectedExit = 0
        IsNegative = $false
    },
    @{
        Id = "case08_lt"
        Name = "Less-than comparison (20 < 50 -> 1)"
        Source = @"
process main⸨⸩ → int64 ⟦
    int64 x ↦ 20 ·
    int64 res ↦ 0 ·
    when x ≺ 50 ⟦
        res ← 1 ·
    ⟧
    yield res ·
⟧
"@
        ExpectedExit = 1
        IsNegative = $false
    },
    @{
        Id = "case09_gt"
        Name = "Greater-than comparison (75 > 50 -> 1)"
        Source = @"
process main⸨⸩ → int64 ⟦
    int64 x ↦ 75 ·
    int64 res ↦ 0 ·
    when x ≻ 50 ⟦
        res ← 1 ·
    ⟧
    yield res ·
⟧
"@
        ExpectedExit = 1
        IsNegative = $false
    },
    @{
        Id = "case10_cond_branch"
        Name = "Conditional branch execution (score > 80 -> 99)"
        Source = @"
process main⸨⸩ → int64 ⟦
    int64 score ↦ 88 ·
    int64 status ↦ 10 ·
    when score ≻ 80 ⟦
        status ← 99 ·
    ⟧
    yield status ·
⟧
"@
        ExpectedExit = 99
        IsNegative = $false
    },
    @{
        Id = "case11_loop_acc"
        Name = "Cycle loop accumulator (sum 1..10 = 55)"
        Source = @"
process main⸨⸩ → int64 ⟦
    int64 i ↦ 1 ·
    int64 acc ↦ 0 ·
    cycle i ≺ 11 ⟦
        acc ← acc ⊕ i ·
        i ← i ⊕ 1 ·
    ⟧
    yield acc ·
⟧
"@
        ExpectedExit = 55
        IsNegative = $false
    },
    @{
        Id = "case12_multi_vars"
        Name = "Multiple local variables (5+10+15+20+25 = 75)"
        Source = @"
process main⸨⸩ → int64 ⟦
    int64 a ↦ 5 ·
    int64 b ↦ 10 ·
    int64 c ↦ 15 ·
    int64 d ↦ 20 ·
    int64 e ↦ 25 ·
    int64 sum ↦ a ⊕ b ⊕ c ⊕ d ⊕ e ·
    yield sum ·
⟧
"@
        ExpectedExit = 75
        IsNegative = $false
    },
    @{
        Id = "case13_var_update"
        Name = "Sequential variable reassignment ((10+20)*2 = 60)"
        Source = @"
process main⸨⸩ → int64 ⟦
    int64 x ↦ 10 ·
    x ← x ⊕ 20 ·
    x ← x ⊗ 2 ·
    yield x ·
⟧
"@
        ExpectedExit = 60
        IsNegative = $false
    },
    @{
        Id = "case14_nested_arith"
        Name = "Nested parenthesized arithmetic ((10+5)*2 = 30)"
        Source = @"
process main⸨⸩ → int64 ⟦
    int64 a ↦ 10 ·
    int64 b ↦ 5 ·
    int64 c ↦ (a ⊕ b) ⊗ 2 ·
    yield c ·
⟧
"@
        ExpectedExit = 30
        IsNegative = $false
    },
    @{
        Id = "case15_win64_align"
        Name = "Win64 16-byte stack frame alignment (7 vars = 28)"
        Source = @"
process main⸨⸩ → int64 ⟦
    int64 v1 ↦ 1 ·
    int64 v2 ↦ 2 ·
    int64 v3 ↦ 3 ·
    int64 v4 ↦ 4 ·
    int64 v5 ↦ 5 ·
    int64 v6 ↦ 6 ·
    int64 v7 ↦ 7 ·
    int64 sum ↦ v1 ⊕ v2 ⊕ v3 ⊕ v4 ⊕ v5 ⊕ v6 ⊕ v7 ·
    yield sum ·
⟧
"@
        ExpectedExit = 28
        IsNegative = $false
    },
    @{
        Id = "case16_neg_undeclared"
        Name = "Negative test: Assignment to undeclared variable"
        Source = @"
process main⸨⸩ → int64 ⟦
    z ← 100 ·
    yield z ·
⟧
"@
        ExpectedExit = -1
        IsNegative = $true
        ExpectedErrorPattern = "Semantic Error: Assignment to undeclared variable 'z'"
    },
    @{
        Id = "case17_neg_syntax"
        Name = "Negative test: Unrecognized syntax construct"
        Source = @"
process main⸨⸩ → int64 ⟦
    invalid_syntax_keyword 9999 ·
⟧
"@
        ExpectedExit = -1
        IsNegative = $true
        ExpectedErrorPattern = "Compiler Syntax Error"
    },
    @{
        Id = "case18_determinism"
        Name = "Bitwise binary compilation determinism"
        Source = @"
process main⸨⸩ → int64 ⟦
    int64 x ↦ 42 ·
    yield x ·
⟧
"@
        ExpectedExit = 42
        IsNegative = $false
        IsDeterminism = $true
    }
)

Write-Host "================================================================================" -ForegroundColor Cyan
Write-Host "   QADAV M86: DIRECT NATIVE COMPILER BACKEND FORENSIC DIFFERENTIAL SUITE       " -ForegroundColor Cyan
Write-Host "================================================================================" -ForegroundColor Cyan
Write-Host ("Working directory: " + $workDir)
Write-Host ("Total test cases:  " + $testCases.Count)
Write-Host ""

$passCount = 0
$failCount = 0
$testResults = [System.Collections.Generic.List[hashtable]]::new()
$startTimeTotal = [System.Diagnostics.Stopwatch]::StartNew()

try {
    foreach ($tc in $testCases) {
        $id = $tc.Id
        $name = $tc.Name
        $isNeg = $tc.IsNegative
        $srcPath = Join-Path $workDir ($id + ".ydv")
        $nativeExe = Join-Path $workDir ($id + "_native.exe")
        $llvmLl = Join-Path $workDir ($id + "_llvm.ll")
        $llvmExe = Join-Path $workDir ($id + "_llvm.exe")

        [System.IO.File]::WriteAllText($srcPath, $tc.Source, [System.Text.Encoding]::UTF8)

        $tcResult = @{
            Id = $id
            Name = $name
            Status = "PENDING"
            NativeExit = "N/A"
            LLVMExit = "N/A"
            Expected = $tc.ExpectedExit
            BinarySize = 0
            CompileTimeMs = 0
            Note = ""
        }

        # Case 18: Determinism
        if ($tc.ContainsKey("IsDeterminism") -and $tc.IsDeterminism) {
            $sw = [System.Diagnostics.Stopwatch]::StartNew()
            $exe1 = Join-Path $workDir ($id + "_run1.exe")
            $exe2 = Join-Path $workDir ($id + "_run2.exe")

            & powershell -ExecutionPolicy Bypass -File $compilerScript compile $srcPath -o $exe1 | Out-Null
            & powershell -ExecutionPolicy Bypass -File $compilerScript compile $srcPath -o $exe2 | Out-Null
            $sw.Stop()

            $hash1 = (Get-FileHash -Path $exe1 -Algorithm SHA256).Hash
            $hash2 = (Get-FileHash -Path $exe2 -Algorithm SHA256).Hash
            $pNative = Start-Process -FilePath $exe1 -PassThru -Wait
            $exitNative = $pNative.ExitCode

            $tcResult.CompileTimeMs = $sw.ElapsedMilliseconds
            $tcResult.NativeExit = $exitNative
            $tcResult.BinarySize = (Get-Item $exe1).Length

            if ($hash1 -eq $hash2 -and $exitNative -eq $tc.ExpectedExit) {
                $tcResult.Status = "PASS"
                $tcResult.Note = ("Bitwise Identical (SHA256: " + $hash1.Substring(0, 16) + "...)")
                $passCount++
                Write-Host ("[PASS] " + $id.PadRight(22) + " | Exit: " + $exitNative + " | Hash match: 100% | Size: " + $tcResult.BinarySize + "B | " + $tcResult.CompileTimeMs + "ms") -ForegroundColor Green
            } else {
                $tcResult.Status = "FAIL"
                $tcResult.Note = "Determinism hash mismatch!"
                $failCount++
                Write-Host ("[FAIL] " + $id.PadRight(22) + " | Hash mismatch!") -ForegroundColor Red
            }
            $testResults.Add($tcResult)
            continue
        }

        # Negative Test Cases
        if ($isNeg) {
            $sw = [System.Diagnostics.Stopwatch]::StartNew()
            $errorThrown = $false
            $capturedError = ""
            try {
                $output = & powershell -ExecutionPolicy Bypass -File $compilerScript compile $srcPath -o $nativeExe 2>&1
                if ($LASTEXITCODE -ne 0) {
                    $errorThrown = $true
                    $capturedError = $output -join "`n"
                }
            } catch {
                $errorThrown = $true
                $capturedError = $_.Exception.Message
            }
            $sw.Stop()
            $tcResult.CompileTimeMs = $sw.ElapsedMilliseconds

            $matchedPattern = $false
            if ($capturedError -match [regex]::Escape($tc.ExpectedErrorPattern) -or $capturedError -like ("*" + $tc.ExpectedErrorPattern + "*")) {
                $matchedPattern = $true
            }

            if ($errorThrown -and $matchedPattern) {
                $tcResult.Status = "PASS"
                $tcResult.Note = ("Correctly trapped diagnostic: " + $tc.ExpectedErrorPattern)
                $passCount++
                Write-Host ("[PASS] " + $id.PadRight(22) + " | Negative Diagnostic Confirmed: " + $tc.ExpectedErrorPattern) -ForegroundColor Green
            } else {
                $tcResult.Status = "FAIL"
                $tcResult.Note = ("Did not trap expected diagnostic! Captured: " + $capturedError)
                $failCount++
                Write-Host ("[FAIL] " + $id.PadRight(22) + " | Did not trap expected diagnostic!") -ForegroundColor Red
            }
            $testResults.Add($tcResult)
            continue
        }

        # Positive Test Cases: Native Compilation
        $swNative = [System.Diagnostics.Stopwatch]::StartNew()
        $nativeOutput = & powershell -ExecutionPolicy Bypass -File $compilerScript compile $srcPath -o $nativeExe 2>&1
        $swNative.Stop()

        if (-not (Test-Path $nativeExe)) {
            $tcResult.Status = "FAIL"
            $tcResult.Note = ("Compilation failed: " + ($nativeOutput -join " "))
            $failCount++
            Write-Host ("[FAIL] " + $id.PadRight(22) + " | Native binary was not generated! " + ($nativeOutput -join " ")) -ForegroundColor Red
            $testResults.Add($tcResult)
            continue
        }

        $tcResult.CompileTimeMs = $swNative.ElapsedMilliseconds
        $tcResult.BinarySize = (Get-Item $nativeExe).Length

        # Run Native Binary
        $pNative = Start-Process -FilePath $nativeExe -PassThru -Wait
        $exitNative = $pNative.ExitCode
        $tcResult.NativeExit = $exitNative

        # LLVM Baseline Compilation
        $llvmSuccess = $false
        $exitLLVM = "N/A"
        try {
            $llvmOutput = & $qynExe emit-llvm $srcPath 2>&1
            if ($LASTEXITCODE -eq 0 -and ($llvmOutput -join "`n") -match "define i32 @`"main`"") {
                [System.IO.File]::WriteAllLines($llvmLl, $llvmOutput, [System.Text.Encoding]::ASCII)
                & clang -O2 $llvmLl -o $llvmExe 2>&1 | Out-Null
                if (Test-Path $llvmExe) {
                    $pLLVM = Start-Process -FilePath $llvmExe -PassThru -Wait
                    $exitLLVM = $pLLVM.ExitCode
                    $llvmSuccess = $true
                }
            }
        } catch {
            $llvmSuccess = $false
        }
        $tcResult.LLVMExit = $exitLLVM

        # Differential & Semantic Assertion
        $diffMatch = $false
        if ($llvmSuccess) {
            $diffMatch = ($exitNative -eq $exitLLVM) -and ($exitNative -eq $tc.ExpectedExit)
            $tcResult.Note = ("Differential match: Native=" + $exitNative + ", LLVM=" + $exitLLVM)
        } else {
            # In cases where legacy qyn emit-llvm does not support newer statements (e.g. cycle loops or when conditionals)
            $diffMatch = ($exitNative -eq $tc.ExpectedExit)
            $tcResult.Note = ("Semantic oracle match: Native=" + $exitNative + " (LLVM frontend unsupported for this syntax)")
        }

        if ($diffMatch) {
            $tcResult.Status = "PASS"
            $passCount++
            Write-Host ("[PASS] " + $id.PadRight(22) + " | Exit: " + $exitNative.ToString().PadRight(4) + " | Expected: " + $tc.ExpectedExit.ToString().PadRight(4) + " | LLVM: " + $exitLLVM.ToString().PadRight(4) + " | Size: " + $tcResult.BinarySize + "B | " + $tcResult.CompileTimeMs + "ms") -ForegroundColor Green
        } else {
            $tcResult.Status = "FAIL"
            $tcResult.Note = ("Exit code mismatch! Native: " + $exitNative + ", Expected: " + $tc.ExpectedExit)
            $failCount++
            Write-Host ("[FAIL] " + $id.PadRight(22) + " | Exit: " + $exitNative + " != Expected: " + $tc.ExpectedExit) -ForegroundColor Red
        }
        $testResults.Add($tcResult)
    }
} finally {
    $startTimeTotal.Stop()
    Write-Host ""
    Write-Host "--------------------------------------------------------------------------------" -ForegroundColor Cyan
    Write-Host ("DIFFERENTIAL SUITE SUMMARY: " + $passCount + " PASSED, " + $failCount + " FAILED in " + $startTimeTotal.ElapsedMilliseconds + " ms") -ForegroundColor Cyan
    Write-Host "--------------------------------------------------------------------------------" -ForegroundColor Cyan

    if (-not $KeepArtifacts -and ($failCount -eq 0)) {
        Write-Host "Cleaning up temporary test workspace: $workDir..." -ForegroundColor DarkGray
        Remove-Item -Path $workDir -Recurse -Force -ErrorAction SilentlyContinue
        # Also clean up root TMP test artifacts
        Remove-Item -Path (Join-Path $repoRoot "TMP\test_simple*") -Force -ErrorAction SilentlyContinue
        Write-Host "Temporary artifacts cleaned up successfully." -ForegroundColor DarkGray
    } else {
        Write-Host ("Preserving test workspace for diagnostic review: " + $workDir) -ForegroundColor Yellow
    }
}

if ($failCount -gt 0) {
    exit 1
} else {
    exit 0
}
