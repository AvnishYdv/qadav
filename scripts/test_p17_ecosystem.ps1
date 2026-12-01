$ErrorActionPreference = "Stop"
$qyn = ".\bin\qyn_native.exe"
New-Item -ItemType Directory -Force -Path TMP\p17_suite | Out-Null

Write-Host "=== P17 TEST 1: Educational Hello Calc + --budget ==="
$bOut = & $qyn examples\p17\p17_hello_calc.ydv --budget -o TMP\p17_suite\p17_calc.exe | Out-String
if ($LASTEXITCODE -ne 0) { throw "p17_hello_calc compile failed" }
if ($bOut -notmatch "BUDGET fn=") { throw "Missing BUDGET output" }
& .\TMP\p17_suite\p17_calc.exe
if ($LASTEXITCODE -ne 0) { throw "p17_hello_calc runtime failed" }

Write-Host "=== P17 TEST 2: QNMF Held-Out Generalization ==="
& $qyn examples\p17\p17_qnmf_generalization.ydv -o TMP\p17_suite\p17_gen.exe
if ($LASTEXITCODE -ne 0) { throw "p17_qnmf_generalization compile failed" }
& .\TMP\p17_suite\p17_gen.exe
if ($LASTEXITCODE -ne 0) { throw "p17_qnmf_generalization runtime failed" }

Write-Host "=== P17 TEST 3: Negative Stack-Frame Cap (code=18) ==="
$utf8BomL = New-Object System.Text.UTF8Encoding($true)
$lines = @("process main" + [char]0x2985 + [char]0x2986 + " " + [char]0x2192 + " int64 " + [char]0x27E6)
for ($k = 0; $k -lt 245; $k++) {
  $lines += ("    int64 v$k " + [char]0x21A6 + " $k " + [char]0x00B7)
}
$lines += ("    yield 0 " + [char]0x00B7)
$lines += ([char]0x27E7)
[System.IO.File]::WriteAllText("TMP\p17_suite\stack_overflow.ydv", ($lines -join "`n"), $utf8BomL)
$ErrorActionPreference = "Continue"
& $qyn TMP\p17_suite\stack_overflow.ydv -o TMP\p17_suite\stack_overflow.exe 2>&1 | Out-Null
$stkRc = $LASTEXITCODE
$ErrorActionPreference = "Stop"
if ($stkRc -eq 0) { throw "Expected compile-time stack budget error (code=18)!" }
Write-Host "stack_cap_neg_rc=$stkRc"

Write-Host "ALL P17 ECOSYSTEM TESTS PASSED"