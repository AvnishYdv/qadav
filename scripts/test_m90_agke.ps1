# scripts/test_m90_agke.ps1
# M90 Phase C: Native AGKE (#17) Test Suite (Positive + Tamper + Negative + Syntax)
$ErrorActionPreference = "Continue"
$enc = New-Object System.Text.UTF8Encoding($false)
$comp = ".\bin\qyn_native.exe"
$passed = 0; $failed = 0

function Assert-Eq($name, $actual, $expected) {
    if ($actual -eq $expected) { Write-Host "  [PASS] $name ($actual)"; $script:passed++ }
    else { Write-Host "  [FAIL] $name : got $actual, expected $expected"; $script:failed++ }
}

Write-Host "=== M90 AGKE (#17) NATIVE TEST SUITE ==="

# 1. Positive + Tamper detection
$posSrc = @"
process main() -> int64 {
    agke_chain gpu_audit capacity = 20 .
    agke_attest gpu_audit kernel = "matmul_2x2" in = "A_B_hash" out = "C_hash" .
    agke_verify gpu_audit into ok1 .

    agke_chain gpu_default .
    agke_attest gpu_default .
    agke_verify gpu_default into ok3 .

    emit "AGKE ok1=" . emit ok1 . emit " ok3_def=" . emit ok3 . emit "\n" .
    when ok1 == 1 && ok3 == 1 { yield 0 . }
    yield 1 .
}
"@
$fPos = "$env:TEMP\m90_agke_pos.ydv"; $ePos = "$env:TEMP\m90_agke_pos.exe"
[IO.File]::WriteAllText($fPos, $posSrc, $enc)
& $comp $fPos -o $ePos | Out-Null
Assert-Eq "AGKE_Compile_Pos" $LASTEXITCODE 0
if ($LASTEXITCODE -eq 0) {
    $out = & $ePos
    Write-Host "  OUT: $out"
    Assert-Eq "AGKE_Run_Pos" $LASTEXITCODE 0
}

# 1b. Existing examples/agke_tamper.ydv (INV-AGKE-4 fail-stop 0xDEADBEEF = -559038737)
$eTam = "$env:TEMP\m90_agke_tam.exe"
& $comp examples\agke_tamper.ydv -o $eTam | Out-Null
Assert-Eq "AGKE_Tamper_Example_Compile" $LASTEXITCODE 0
if ($LASTEXITCODE -eq 0) {
    $tout = (& $eTam | Out-String)
    Assert-Eq "AGKE_Tamper_FailStop_DEADBEEF" $LASTEXITCODE -559038737
    if ($tout -notmatch "incorrectly passed") { Write-Host "  [PASS] AGKE_Tamper_NoFalsePass"; $passed++ }
    else { Write-Host "  [FAIL] AGKE_Tamper_NoFalsePass : $tout"; $failed++ }
}
Remove-Item $eTam -ErrorAction SilentlyContinue

# 2. Negative: Undeclared chain in agke_attest
$fNU = "$env:TEMP\m90_agke_nu.ydv"
[IO.File]::WriteAllText($fNU, "process main() -> int64 {`n  agke_attest missing_chain .`n  yield 0 .`n}`n", $enc)
& $comp --check $fNU 2>&1 | Out-Null
Assert-Eq "AGKE_Neg_UndeclaredChain" $LASTEXITCODE 4

# 3. Negative: Invalid syntax in agke_verify
$fNS = "$env:TEMP\m90_agke_ns.ydv"
[IO.File]::WriteAllText($fNS, "process main() -> int64 {`n  agke_chain c .`n  agke_verify c badkw out .`n  yield 0 .`n}`n", $enc)
& $comp --check $fNS 2>&1 | Out-Null
Assert-Eq "AGKE_Neg_InvalidSyntax" $LASTEXITCODE 2

Remove-Item $fPos, $ePos, $fNU, $fNS -ErrorAction SilentlyContinue
Write-Host "=== M90 AGKE SUMMARY: $passed PASSED, $failed FAILED ==="
if ($failed -gt 0) { exit 1 }
exit 0
