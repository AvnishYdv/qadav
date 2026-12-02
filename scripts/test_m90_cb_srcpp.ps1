# scripts/test_m90_cb_srcpp.ps1
# M90 Phase B: Native CB-SRCPP (#14) Test Suite (Positive + Negative + Tamper + Syntax)
$ErrorActionPreference = "Continue"
$enc = New-Object System.Text.UTF8Encoding($false)
$comp = ".\bin\qyn_native.exe"
$passed = 0; $failed = 0

function Assert-Eq($name, $actual, $expected) {
    if ($actual -eq $expected) { Write-Host "  [PASS] $name ($actual)"; $script:passed++ }
    else { Write-Host "  [FAIL] $name : got $actual, expected $expected"; $script:failed++ }
}

Write-Host "=== M90 CB-SRCPP (#14) NATIVE TEST SUITE ==="

# 1. Positive + Grant + Revoke + Unauthorized Key + Wrong Vault + Expired Token
$posSrc = @"
process main() -> int64 {
    recall_token dr_tok for secure_vault on research_agent {
        keys = ["patient_record", "lab_summary"],
        expiry = 3600
    } .
    int64 r_ok = recall_scoped secure_vault["patient_record"] with dr_tok .
    int64 r_ok2 = recall_scoped secure_vault["lab_summary"] with dr_tok .
    int64 r_unauth_key = recall_scoped secure_vault["secret_admin_key"] with dr_tok .
    int64 r_wrong_vault = recall_scoped other_vault["patient_record"] with dr_tok .

    grant dr_tok to audit_agent .
    int64 r_after_grant = recall_scoped secure_vault["patient_record"] with dr_tok .

    revoke dr_tok .
    int64 r_after_revoke = recall_scoped secure_vault["patient_record"] with dr_tok .

    recall_token exp_tok for secure_vault on research_agent {
        keys = ["patient_record"],
        expiry = 0
    } .
    int64 r_expired = recall_scoped secure_vault["patient_record"] with exp_tok .

    emit "CBSRCPP ok=" . emit r_ok . emit " ok2=" . emit r_ok2 .
         emit " unauth=" . emit r_unauth_key . emit " wv=" . emit r_wrong_vault .
         emit " gr=" . emit r_after_grant . emit " rev=" . emit r_after_revoke .
         emit " exp=" . emit r_expired . emit "\n" .

    when r_ok == 1 && r_ok2 == 1 && r_unauth_key < 0 && r_wrong_vault < 0 && r_after_grant == 1 && r_after_revoke < 0 && r_expired < 0 {
        yield 0 .
    }
    yield 1 .
}
"@
$fPos = "$env:TEMP\m90_cbs_pos.ydv"; $ePos = "$env:TEMP\m90_cbs_pos.exe"
[IO.File]::WriteAllText($fPos, $posSrc, $enc)
& $comp $fPos -o $ePos | Out-Null
Assert-Eq "CBSRCPP_Compile_Pos" $LASTEXITCODE 0
if ($LASTEXITCODE -eq 0) {
    $out = & $ePos
    Write-Host "  OUT: $out"
    Assert-Eq "CBSRCPP_Run_Pos" $LASTEXITCODE 0
}

# 2. Negative: Invalid syntax (missing expiry)
$negSyn = "process main() -> int64 {`n  recall_token t for v on a { keys = [`"k`"] } .`n  yield 0 .`n}`n"
$fNS = "$env:TEMP\m90_cbs_ns.ydv"
[IO.File]::WriteAllText($fNS, $negSyn, $enc)
& $comp --check $fNS 2>&1 | Out-Null
Assert-Eq "CBSRCPP_Neg_MissingExpiry" $LASTEXITCODE 2

# 3. Negative: Undeclared token in revoke / recall_scoped
$negUndec = "process main() -> int64 {`n  revoke missing_tok .`n  yield 0 .`n}`n"
$fNU = "$env:TEMP\m90_cbs_nu.ydv"
[IO.File]::WriteAllText($fNU, $negUndec, $enc)
& $comp --check $fNU 2>&1 | Out-Null
Assert-Eq "CBSRCPP_Neg_UndeclaredTok" $LASTEXITCODE 4

Remove-Item $fPos, $ePos, $fNS, $fNU -ErrorAction SilentlyContinue
Write-Host "=== M90 CB-SRCPP SUMMARY: $passed PASSED, $failed FAILED ==="
if ($failed -gt 0) { exit 1 }
exit 0
