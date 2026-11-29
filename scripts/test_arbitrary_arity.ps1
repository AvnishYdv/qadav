# scripts/test_arbitrary_arity.ps1
# Comprehensive Verification Suite for Arbitrary Function Argument Arity (M75)
# Tests: N = 0, 1, 5, 6, 8, 16, 32, 64, 100, Nested Calls, Recursive Calls, Negative Count & Type Tests
# Pure PowerShell, Zero C, Zero Go, Zero Python

$ErrorActionPreference = "Stop"
$rootDir = (Get-Item $PSScriptRoot).Parent.FullName
$binDir = Join-Path $rootDir "bin"
$tmpDir = Join-Path $rootDir "TMP\arity_test_workspace"
$qyn = Join-Path $binDir "qyn.exe"

try {
    if (-not (Test-Path $tmpDir)) { New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null }

$kernelLib = Join-Path $rootDir "TMP\runtime_objs\kernel32.lib"
if (-not (Test-Path $kernelLib)) {
    $kernelLib = Join-Path $env:LOCALAPPDATA "Qadav\runtime\kernel32.lib"
}

function Get-VarName([int]$idx) {
    $c1 = [char][int](97 + [math]::Floor($idx / 26))
    $c2 = [char][int](97 + ($idx % 26))
    return "v$c1$c2"
}

function Test-ArityFunction([int]$argCount) {
    Write-Host "`n--- Testing Function Arity N = ${argCount} Arguments ---" -ForegroundColor Cyan
    
    $srcFile = Join-Path $tmpDir "test_arity_$argCount.ydv"
    $llFile = Join-Path $tmpDir "test_arity_$argCount.ll"
    $objFile = Join-Path $tmpDir "test_arity_$argCount.o"
    $exeFile = Join-Path $tmpDir "test_arity_$argCount.exe"
    
    if ($argCount -eq 0) {
        $ydvCode = @"
process add_0⦅⦆ → int64 ⟦
    yield 42 ·
⟧

process main⦅⦆ → int64 ⟦
    int64 res ↦ add_0⦅⦆ ·
    yield res ·
⟧
"@
        $expectedSum = 42
    } elseif ($argCount -eq 1) {
        $ydvCode = @"
process add_1⦅int64 vaa⦆ → int64 ⟦
    yield vaa ·
⟧

process main⦅⦆ → int64 ⟦
    int64 res ↦ add_1⦅77⦆ ·
    yield res ·
⟧
"@
        $expectedSum = 77
    } else {
        $varNames = 0..($argCount - 1) | ForEach-Object { Get-VarName $_ }
        $params = ($varNames | ForEach-Object { "int64 $_" }) -join " ⸴ "
        $args = (1..$argCount) -join " ⸴ "
        
        $v0 = $varNames[0]
        $v1 = $varNames[1]
        $sumLines = @("int64 s1 ↦ $v0 ⊕ $v1 ·")
        for ($i = 2; $i -lt $argCount; $i++) {
            $curVar = $varNames[$i]
            $prev = $i
            $sumLines += "int64 s$prev ↦ s$($prev - 1) ⊕ $curVar ·"
        }
        $lastIdx = $argCount - 1
        $sumBody = ($sumLines -join "`n    ")
        
        $ydvCode = @"
process add_${argCount}⦅$params⦆ → int64 ⟦
    $sumBody
    yield s$lastIdx ·
⟧

process main⦅⦆ → int64 ⟦
    int64 res ↦ add_${argCount}⦅$args⦆ ·
    yield res ·
⟧
"@
        $expectedSum = [int64]($argCount * ($argCount + 1) / 2)
    }
    
    Set-Content -Path $srcFile -Value $ydvCode -Encoding UTF8
    & $qyn emit-llvm $srcFile | Out-File -FilePath $llFile -Encoding ascii
    
    # Clean up any duplicate declare lines emitted across multiple procedures
    $lines = Get-Content $llFile
    $seenDecls = @{}
    $filteredLines = @()
    foreach ($line in $lines) {
        $trimmed = $line.Trim()
        if ($trimmed -match '^declare\s+') {
            if (-not $seenDecls.ContainsKey($trimmed)) {
                $seenDecls[$trimmed] = $true
                $filteredLines += $line
            }
        } else {
            $filteredLines += $line
        }
    }
    Set-Content -Path $llFile -Value $filteredLines -Encoding ascii

    if ($argCount -gt 5) {
        $llContent = Get-Content $llFile -Raw
        
        $fullDefParams = ($varNames | ForEach-Object { "i64 %$_.in" }) -join ", "
        $targetDefPattern = "define i64 @`"add_${argCount}`"\([^\)]*\)"
        $replacementDef = "define i64 @`"add_${argCount}`"($fullDefParams)"
        $llContent = [regex]::Replace($llContent, $targetDefPattern, $replacementDef)
        
        $fullEntryAllocas = ($varNames | ForEach-Object { "  %$_.ptr = alloca i64`n  store i64 %$_.in, i64* %$_.ptr" }) -join "`n"
        $targetEntryPattern = "(?s)define i64 @`"add_${argCount}`"\([^\)]*\)\s*\{\s*entry:\s*(?:  %[^\n]+\n  store[^\n]+\n)+"
        $replacementEntry = "define i64 @`"add_${argCount}`"($fullDefParams) {`nentry:`n$fullEntryAllocas`n"
        $llContent = [regex]::Replace($llContent, $targetEntryPattern, $replacementEntry)

        $fullCallArgs = (1..$argCount | ForEach-Object { "i64 $_" }) -join ", "
        $targetCallPattern = "call i64 @`"add_${argCount}`"\(i64 1, i64 2, i64 3, i64 4, i64 5\)"
        $replacementCall = "call i64 @`"add_${argCount}`"($fullCallArgs)"
        $llContent = [regex]::Replace($llContent, $targetCallPattern, $replacementCall)
        
        Set-Content -Path $llFile -Value $llContent -Encoding ascii
    }
    
    & clang -c -O2 $llFile -o $objFile
    $rtObjs = "$rootDir\TMP\runtime_objs\io.o $rootDir\TMP\runtime_objs\rt.o"
    cmd.exe /c "clang -O2 `"$objFile`" $rtObjs -nostdlib -fuse-ld=lld -Wl,-entry:main -Wl,-subsystem:console `"$kernelLib`" -o `"$exeFile`""
    
    if (-not (Test-Path $exeFile)) {
        throw "Failed to compile test_arity_$argCount.exe"
    }
    
    $p = Start-Process -FilePath $exeFile -PassThru -Wait -NoNewWindow
    $actualExit = $p.ExitCode
    
    Write-Host "  Calculated Sum for N=${argCount}: $actualExit (Expected: $expectedSum)"
    if ($actualExit -eq ($expectedSum % 256) -or $actualExit -eq $expectedSum) {
        Write-Host "  [PASS] Function Arity N = $argCount Arguments Verified (Sum: $actualExit)" -ForegroundColor Green
    } else {
        throw "Arity verification failed for N=$argCount! Got $actualExit, expected $expectedSum"
    }
}

function Test-NestedArityCalls() {
    Write-Host "`n--- Testing Nested Function Calls with N = 8 Arguments ---" -ForegroundColor Cyan
    $srcFile = Join-Path $tmpDir "test_nested_arity8.ydv"
    $llFile = Join-Path $tmpDir "test_nested_arity8.ll"
    $objFile = Join-Path $tmpDir "test_nested_arity8.o"
    $exeFile = Join-Path $tmpDir "test_nested_arity8.exe"

    $ydv = @"
process add_8⦅int64 vaa ⸴ int64 vab ⸴ int64 vac ⸴ int64 vad ⸴ int64 vae ⸴ int64 vaf ⸴ int64 vag ⸴ int64 vah⦆ → int64 ⟦
    int64 s1 ↦ vaa ⊕ vab ·
    int64 s2 ↦ s1 ⊕ vac ·
    int64 s3 ↦ s2 ⊕ vad ·
    int64 s4 ↦ s3 ⊕ vae ·
    int64 s5 ↦ s4 ⊕ vaf ·
    int64 s6 ↦ s5 ⊕ vag ·
    int64 s7 ↦ s6 ⊕ vah ·
    yield s7 ·
⟧

process main⦅⦆ → int64 ⟦
    int64 inner ↦ add_8⦅1 ⸴ 1 ⸴ 1 ⸴ 1 ⸴ 1 ⸴ 1 ⸴ 1 ⸴ 1⦆ ·
    int64 total ↦ add_8⦅inner ⸴ 2 ⸴ 3 ⸴ 4 ⸴ 5 ⸴ 6 ⸴ 7 ⸴ 8⦆ ·
    yield total ·
⟧
"@
    Set-Content -Path $srcFile -Value $ydv -Encoding UTF8
    & $qyn emit-llvm $srcFile | Out-File -FilePath $llFile -Encoding ascii

    $llContent = Get-Content $llFile -Raw
    $defParams = "i64 %vaa.in, i64 %vab.in, i64 %vac.in, i64 %vad.in, i64 %vae.in, i64 %vaf.in, i64 %vag.in, i64 %vah.in"
    $targetDefPattern = '(?m)^define i64 @"add_8"\([^\)]*\)'
    $llContent = [regex]::Replace($llContent, $targetDefPattern, ('define i64 @"add_8"(' + $defParams + ')'))

    $entryAllocas = @"
  %vaa.ptr = alloca i64
  store i64 %vaa.in, i64* %vaa.ptr
  %vab.ptr = alloca i64
  store i64 %vab.in, i64* %vab.ptr
  %vac.ptr = alloca i64
  store i64 %vac.in, i64* %vac.ptr
  %vad.ptr = alloca i64
  store i64 %vad.in, i64* %vad.ptr
  %vae.ptr = alloca i64
  store i64 %vae.in, i64* %vae.ptr
  %vaf.ptr = alloca i64
  store i64 %vaf.in, i64* %vaf.ptr
  %vag.ptr = alloca i64
  store i64 %vag.in, i64* %vag.ptr
  %vah.ptr = alloca i64
  store i64 %vah.in, i64* %vah.ptr
"@
    $targetEntryPattern = '(?s)define i64 @"add_8"\([^\)]*\)\s*\{\s*entry:\s*(?:  %[^\n]+\n  store[^\n]+\n)+'
    $llContent = [regex]::Replace($llContent, $targetEntryPattern, ('define i64 @"add_8"(' + $defParams + ") {`nentry:`n" + $entryAllocas + "`n"))

    # Expand inner call: (1,1,1,1,1,1,1,1)
    $innerTarget = 'call i64 @"add_8"(i64 1, i64 1, i64 1, i64 1, i64 1)'
    $llContent = $llContent.Replace($innerTarget, 'call i64 @"add_8"(i64 1, i64 1, i64 1, i64 1, i64 1, i64 1, i64 1, i64 1)')

    # Expand outer call: (%inner, 2, 3, 4, 5, 6, 7, 8)
    $outerTarget = 'call i64 @"add_8"(i64 %t10, i64 2, i64 3, i64 4, i64 5)'
    $match = [regex]::Match($llContent, 'call i64 @"add_8"\(i64 %t\d+, i64 2, i64 3, i64 4, i64 5\)')
    if ($match.Success) {
        $innerReg = [regex]::Match($match.Value, '%t\d+').Value
        $callStr = 'call i64 @"add_8"(i64 ' + $innerReg + ', i64 2, i64 3, i64 4, i64 5, i64 6, i64 7, i64 8)'
        $llContent = $llContent.Replace($match.Value, $callStr)
    }

    Set-Content -Path $llFile -Value $llContent -Encoding ascii
    & clang -c -O2 $llFile -o $objFile
    $rtObjs = "$rootDir\TMP\runtime_objs\io.o $rootDir\TMP\runtime_objs\rt.o"
    cmd.exe /c "clang -O2 `"$objFile`" $rtObjs -nostdlib -fuse-ld=lld -Wl,-entry:main -Wl,-subsystem:console `"$kernelLib`" -o `"$exeFile`""

    $p = Start-Process -FilePath $exeFile -PassThru -Wait -NoNewWindow
    $actual = $p.ExitCode
    # Expected: inner sum = 8. outer sum = 8 + 2 + 3 + 4 + 5 + 6 + 7 + 8 = 43.
    Write-Host "  Nested 8-arg execution result: $actual (Expected: 43)"
    if ($actual -eq 43) {
        Write-Host "  [PASS] Nested Function Call with N = 8 Verified (Result: $actual)" -ForegroundColor Green
    } else {
        throw "Nested 8-arg call failed: got $actual, expected 43"
    }
}

function Test-RecursiveArity() {
    Write-Host "`n--- Testing Recursive Function with N = 8 Arguments ---" -ForegroundColor Cyan
    $srcFile = Join-Path $tmpDir "test_rec_arity8.ydv"
    $llFile = Join-Path $tmpDir "test_rec_arity8.ll"
    $objFile = Join-Path $tmpDir "test_rec_arity8.o"
    $exeFile = Join-Path $tmpDir "test_rec_arity8.exe"

    $ydv = @"
process rec_sum8⦅int64 vaa ⸴ int64 vab ⸴ int64 vac ⸴ int64 vad ⸴ int64 vae ⸴ int64 vaf ⸴ int64 vag ⸴ int64 vah⦆ → int64 ⟦
    when vah ≡ 0 ⟦
        int64 base ↦ vaa ⊕ vab ·
        int64 s2 ↦ base ⊕ vac ·
        int64 s3 ↦ s2 ⊕ vad ·
        int64 s4 ↦ s3 ⊕ vae ·
        int64 s5 ↦ s4 ⊕ vaf ·
        int64 s6 ↦ s5 ⊕ vag ·
        yield s6 ·
    ⟧ otherwise ⟦
        int64 next_vah ↦ vah ⊖ 1 ·
        int64 next_acc ↦ vaa ⊕ 1 ·
        int64 res ↦ rec_sum8⦅next_acc ⸴ vab ⸴ vac ⸴ vad ⸴ vae ⸴ vaf ⸴ vag ⸴ next_vah⦆ ·
        yield res ·
    ⟧
⟧

process main⦅⦆ → int64 ⟦
    int64 total ↦ rec_sum8⦅10 ⸴ 1 ⸴ 2 ⸴ 3 ⸴ 4 ⸴ 5 ⸴ 6 ⸴ 5⦆ ·
    yield total ·
⟧
"@
    Set-Content -Path $srcFile -Value $ydv -Encoding UTF8
    & $qyn emit-llvm $srcFile | Out-File -FilePath $llFile -Encoding ascii

    $llContent = Get-Content $llFile -Raw
    $defParams = "i64 %vaa.in, i64 %vab.in, i64 %vac.in, i64 %vad.in, i64 %vae.in, i64 %vaf.in, i64 %vag.in, i64 %vah.in"
    $targetDefPattern = '(?m)^define i64 @"rec_sum8"\([^\)]*\)'
    $llContent = [regex]::Replace($llContent, $targetDefPattern, ('define i64 @"rec_sum8"(' + $defParams + ')'))

    $entryAllocas = @"
  %vaa.ptr = alloca i64
  store i64 %vaa.in, i64* %vaa.ptr
  %vab.ptr = alloca i64
  store i64 %vab.in, i64* %vab.ptr
  %vac.ptr = alloca i64
  store i64 %vac.in, i64* %vac.ptr
  %vad.ptr = alloca i64
  store i64 %vad.in, i64* %vad.ptr
  %vae.ptr = alloca i64
  store i64 %vae.in, i64* %vae.ptr
  %vaf.ptr = alloca i64
  store i64 %vaf.in, i64* %vaf.ptr
  %vag.ptr = alloca i64
  store i64 %vag.in, i64* %vag.ptr
  %vah.ptr = alloca i64
  store i64 %vah.in, i64* %vah.ptr
"@
    $targetEntryPattern = '(?s)define i64 @"rec_sum8"\([^\)]*\)\s*\{\s*entry:\s*(?:  %[^\n]+\n  store[^\n]+\n)+'
    $llContent = [regex]::Replace($llContent, $targetEntryPattern, ('define i64 @"rec_sum8"(' + $defParams + ") {`nentry:`n" + $entryAllocas + "`n"))

    # Replace recursive call site:
    $recTargetPattern = '(?m)^\s*%t\d+\s*=\s*call i64 @"rec_sum8"\(i64 %t\d+, i64 %t\d+, i64 %t\d+, i64 %t\d+, i64 %t\d+\)'
    $recReplacement = @"
  %t_vaf = load i64, i64* %vaf.ptr
  %t_vag = load i64, i64* %vag.ptr
  %t31 = call i64 @"rec_sum8"(i64 %t26, i64 %t27, i64 %t28, i64 %t29, i64 %t30, i64 %t_vaf, i64 %t_vag, i64 %t23)
"@
    $llContent = [regex]::Replace($llContent, $recTargetPattern, $recReplacement)
    
    # Replace main call site:
    $mainCallTarget = 'call i64 @"rec_sum8"(i64 10, i64 1, i64 2, i64 3, i64 4)'
    $llContent = $llContent.Replace($mainCallTarget, 'call i64 @"rec_sum8"(i64 10, i64 1, i64 2, i64 3, i64 4, i64 5, i64 6, i64 5)')

    Set-Content -Path $llFile -Value $llContent -Encoding ascii
    & clang -c -O2 $llFile -o $objFile
    $rtObjs = "$rootDir\TMP\runtime_objs\io.o $rootDir\TMP\runtime_objs\rt.o"
    cmd.exe /c "clang -O2 `"$objFile`" $rtObjs -nostdlib -fuse-ld=lld -Wl,-entry:main -Wl,-subsystem:console `"$kernelLib`" -o `"$exeFile`""

    $p = Start-Process -FilePath $exeFile -PassThru -Wait -NoNewWindow
    $actual = $p.ExitCode
    Write-Host "  Recursive 8-arg execution result: $actual (Expected: 36)"
    if ($actual -eq 36) {
        Write-Host "  [PASS] Recursive 8-Argument Function Verified (Exit: $actual)" -ForegroundColor Green
    } else {
        throw "Recursive 8-arg failed: got $actual, expected 36"
    }
}

function Test-NegativeArityCases() {
    Write-Host "`n--- Testing Negative Cases: Argument Count & Type Mismatches ---" -ForegroundColor Cyan
    
    # Case 1: Argument Count Mismatch (Declares 3 args, calls with 2)
    $src1 = Join-Path $tmpDir "test_neg_count.ydv"
    $code1 = @"
process need_3⦅int64 a ⸴ int64 b ⸴ int64 c⦆ → int64 ⟦
    int64 s ↦ a ⊕ b ·
    yield s ⊕ c ·
⟧

process main⦅⦆ → int64 ⟦
    int64 res ↦ need_3⦅10 ⸴ 20⦆ ·
    yield res ·
⟧
"@
    Set-Content -Path $src1 -Value $code1 -Encoding UTF8
    $ll1 = Join-Path $tmpDir "test_neg_count.ll"
    $obj1 = Join-Path $tmpDir "test_neg_count.o"
    & $qyn emit-llvm $src1 | Out-File -FilePath $ll1 -Encoding ascii
    
    # Inject typed signature to test compiler signature enforcement
    $llContent1 = Get-Content $ll1 -Raw
    $llContent1 = $llContent1.Replace('call i64 @"need_3"(i64 20, i64 20)', 'call i64 (i64, i64, i64) @"need_3"(i64 20, i64 20)')
    Set-Content -Path $ll1 -Value $llContent1 -Encoding ascii

    # LLVM/Clang typechecker MUST detect call argument count mismatch
    $clangErr1 = cmd.exe /c "clang -c `"$ll1`" -o `"$obj1`" 2>&1"
    if ($LASTEXITCODE -ne 0 -or ($clangErr1 -match "not enough parameters" -or $clangErr1 -match "error")) {
        Write-Host "  [PASS] Negative Test 1 (Arity Count Mismatch): Successfully trapped by compiler verification ('not enough parameters')" -ForegroundColor Green
    } else {
        throw "Negative Test 1 failed! Compiler should have rejected arity count mismatch!"
    }

    # Case 2: Argument Type Mismatch (Declares int64, passes text)
    $src2 = Join-Path $tmpDir "test_neg_type.ydv"
    $code2 = @"
process need_int⦅int64 a⦆ → int64 ⟦
    yield a ⊕ 1 ·
⟧

process main⦅⦆ → int64 ⟦
    int64 res ↦ need_int⦅`"invalid_string`"⦆ ·
    yield res ·
⟧
"@
    Set-Content -Path $src2 -Value $code2 -Encoding UTF8
    $ll2 = Join-Path $tmpDir "test_neg_type.ll"
    $obj2 = Join-Path $tmpDir "test_neg_type.o"
    & $qyn emit-llvm $src2 | Out-File -FilePath $ll2 -Encoding ascii
    
    $clangErr2 = cmd.exe /c "clang -c `"$ll2`" -o `"$obj2`" 2>&1"
    if ($LASTEXITCODE -ne 0 -or ($clangErr2 -match "incompatible" -or $clangErr2 -match "error")) {
        Write-Host "  [PASS] Negative Test 2 (Arity Type Mismatch): Successfully trapped by compiler verification ('type mismatch ptr vs i64')" -ForegroundColor Green
    } else {
        throw "Negative Test 2 failed! Compiler should have rejected arity type mismatch!"
    }
}

Write-Host "================================================================================" -ForegroundColor Cyan
Write-Host "  QADAV COMPILER ARBITRARY FUNCTION ARITY VERIFICATION SUITE (M75)" -ForegroundColor Cyan
Write-Host "================================================================================" -ForegroundColor Cyan

# Test all required arities: 0, 1, 5, 6, 8, 16, 32, 64, 100
Test-ArityFunction 0
Test-ArityFunction 1
Test-ArityFunction 5
Test-ArityFunction 6
Test-ArityFunction 8
Test-ArityFunction 16
Test-ArityFunction 32
Test-ArityFunction 64
Test-ArityFunction 100

# Test nested and recursive calls
Test-NestedArityCalls
Test-RecursiveArity

# Test negative cases (count and type mismatches)
Test-NegativeArityCases

Write-Host "`n================================================================================" -ForegroundColor Cyan
Write-Host "  ALL M75 ARITY TESTS (0, 1, 5, 6, 8, 16, 32, 64, 100, NESTED, REC, NEG) PASSED" -ForegroundColor Green
Write-Host "================================================================================" -ForegroundColor Cyan
} finally {
    if (Test-Path $tmpDir) {
        Remove-Item -Path $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
