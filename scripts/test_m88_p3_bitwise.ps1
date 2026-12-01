# scripts/test_m88_p3_bitwise.ps1
# M88-P3-F Verification Suite: 64-bit Bitwise, Shift, Unary NOT/NEG, Relational (<=, >=), Logical (&&/∧, ||/∨)

$ErrorActionPreference = "Stop"
$rootDir = Resolve-Path (Join-Path $PSScriptRoot "..")
$tmpDir = Join-Path $rootDir "TMP\m88_p3_bitwise"
$origLoc = Get-Location

try {
    if (Test-Path $tmpDir) { Remove-Item -Recurse -Force $tmpDir }
    New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null

    Write-Host "================================================================================" -ForegroundColor Cyan
    Write-Host "  M88-P3-F: BITWISE, SHIFT, RELATIONAL & LOGICAL OPS VERIFICATION" -ForegroundColor Cyan
    Write-Host "================================================================================" -ForegroundColor Cyan

    $s1Exe = Join-Path $rootDir "bin\qyn_native.exe"
    $compilerExe = Join-Path $tmpDir "qyn_native_e2e.exe"
    if (-not (Test-Path $s1Exe)) { throw "Missing bin\qyn_native.exe" }
    & $s1Exe (Join-Path $rootDir "compiler\qyn_native.ydv") -o $compilerExe
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $compilerExe)) { throw "Failed to compile qyn_native.ydv" }

    Set-Location $tmpDir
    $passed = 0
    $failed = 0

    function Test-BitOp([string]$name, [string]$src, [int]$expectedExit) {
        $inFile = Join-Path $tmpDir "qyn_input.ydv"
        $outFile = Join-Path $tmpDir "out_$name.exe"
        if (Test-Path $outFile) { Remove-Item $outFile -Force }
        [System.IO.File]::WriteAllText($inFile, $src, [System.Text.UTF8Encoding]::new($false))
        cmd.exe /c "`"$compilerExe`" --stdin < `"$inFile`" > `"$outFile`""
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path $outFile)) {
            Write-Host "  [FAIL] $name (Compile failed rc=$LASTEXITCODE)" -ForegroundColor Red
            $script:failed++
            return
        }
        & $outFile
        $rc = $LASTEXITCODE
        if ($rc -eq $expectedExit) {
            Write-Host "  [PASS] $name -> exit=$rc (expected=$expectedExit)" -ForegroundColor Green
            $script:passed++
        } else {
            Write-Host "  [FAIL] $name -> exit=$rc (expected=$expectedExit)" -ForegroundColor Red
            $script:failed++
        }
    }

    Test-BitOp "Bitwise_AND"     "process main() { yield 255 & 15 . }" 15
    Test-BitOp "Bitwise_OR"      "process main() { yield 240 | 15 . }" 255
    Test-BitOp "Bitwise_XOR"     "process main() { yield 255 ^ 240 . }" 15
    Test-BitOp "Bitwise_NOT"     "process main() { yield (~0) & 255 . }" 255
    Test-BitOp "Unary_Neg"       "process main() { yield 50 + (-8) . }" 42
    Test-BitOp "Shift_Left"      "process main() { yield 1 << 4 . }" 16
    Test-BitOp "Shift_Right"     "process main() { yield 256 >> 3 . }" 32
    Test-BitOp "Logical_AND_T"   "process main() { yield 5 && 9 . }" 1
    Test-BitOp "Logical_AND_F"   "process main() { yield 1 && 0 . }" 0
    Test-BitOp "Logical_OR_T"    "process main() { yield 0 || 7 . }" 1
    Test-BitOp "Logical_OR_F"    "process main() { yield 0 || 0 . }" 0
    Test-BitOp "Relational_LE_T" "process main() { yield 3 <= 3 . }" 1
    Test-BitOp "Relational_LE_F" "process main() { yield 4 <= 3 . }" 0
    Test-BitOp "Relational_GE_T" "process main() { yield 5 >= 5 . }" 1
    Test-BitOp "Relational_GE_F" "process main() { yield 4 >= 5 . }" 0
    Test-BitOp "UTF8_Logic_Rel"  "process main() { int64 a = 3 . int64 b = 5 . yield (a ≼ 3 ∧ b ≽ 5) ∨ (0 ∧ 1) . }" 1

    Write-Host "`n================================================================================" -ForegroundColor Cyan
    Write-Host "  M88-P3-F SUMMARY: $passed PASSED, $failed FAILED" -ForegroundColor $(if ($failed -eq 0) { "Green" } else { "Red" })
    Write-Host "================================================================================" -ForegroundColor Cyan
    if ($failed -ne 0) { exit 1 }
} finally {
    Set-Location $origLoc
    if (Test-Path $tmpDir) { Remove-Item -Recurse -Force $tmpDir -ErrorAction SilentlyContinue }
}
