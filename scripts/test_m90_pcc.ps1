# scripts/test_m90_pcc.ps1
# M90 Phase D: Native PCC (#25) Test Suite (examples/pcc_demo.ydv + pcc_tamper.ydv + Negative)
$ErrorActionPreference = "Continue"
$enc = New-Object System.Text.UTF8Encoding($false)
$comp = ".\bin\qyn_native.exe"
$passed = 0; $failed = 0

function Assert-Eq($name, $actual, $expected) {
    if ($actual -eq $expected) { Write-Host "  [PASS] $name ($actual)"; $script:passed++ }
    else { Write-Host "  [FAIL] $name : got $actual, expected $expected"; $script:failed++ }
}

Write-Host "=== M90 PCC (#25) NATIVE TEST SUITE ==="

# 1. Existing examples/pcc_demo.ydv
$e1 = "$env:TEMP\m90_pcc_d.exe"
& $comp examples\pcc_demo.ydv -o $e1 | Out-Null
Assert-Eq "PCC_Demo_Compile" $LASTEXITCODE 0
if ($LASTEXITCODE -eq 0) {
    $out1 = (& $e1 | Out-String).Trim()
    Assert-Eq "PCC_Demo_Run" $LASTEXITCODE 0
    if ($out1 -match "1$") { Write-Host "  [PASS] PCC_Demo_Verified_1"; $passed++ }
    else { Write-Host "  [FAIL] PCC_Demo_Verified_1 : $out1"; $failed++ }
}

# 2. Existing examples/pcc_tamper.ydv
$e2 = "$env:TEMP\m90_pcc_t.exe"
& $comp examples\pcc_tamper.ydv -o $e2 | Out-Null
Assert-Eq "PCC_Tamper_Compile" $LASTEXITCODE 0
if ($LASTEXITCODE -eq 0) {
    $out2 = (& $e2 | Out-String).Trim()
    Assert-Eq "PCC_Tamper_Run" $LASTEXITCODE 0
    Assert-Eq "PCC_Tamper_Output_0" $out2 "0"
}

# 3. Negative: Undeclared cert in pcc_verify
$fNU = "$env:TEMP\m90_pcc_nu.ydv"
[IO.File]::WriteAllText($fNU, "process main() -> int64 {`n  pcc_verify missing_cert into v .`n  yield 0 .`n}`n", $enc)
& $comp --check $fNU 2>&1 | Out-Null
Assert-Eq "PCC_Neg_UndeclaredCert" $LASTEXITCODE 4

# 4. Negative: Invalid syntax in pcc_attest
$fNS = "$env:TEMP\m90_pcc_ns.ydv"
[IO.File]::WriteAllText($fNS, "process main() -> int64 {`n  pcc_attest bad = 1 into c .`n  yield 0 .`n}`n", $enc)
& $comp --check $fNS 2>&1 | Out-Null
Assert-Eq "PCC_Neg_InvalidSyntax" $LASTEXITCODE 2

Remove-Item $e1, $e2, $fNU, $fNS -ErrorAction SilentlyContinue
Write-Host "=== M90 PCC SUMMARY: $passed PASSED, $failed FAILED ==="
if ($failed -gt 0) { exit 1 }
exit 0
