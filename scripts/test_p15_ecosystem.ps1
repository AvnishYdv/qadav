$ErrorActionPreference = "Stop"
$qyn = ".\bin\qyn_native.exe"
New-Item -ItemType Directory -Force -Path TMP\p15_suite | Out-Null
New-Item -ItemType Directory -Force -Path TMP\p15_cluster | Out-Null

Write-Host "=== P15 TEST 1: const immutability positive & negative (code=17) ==="
$utf8BomLocal = New-Object System.Text.UTF8Encoding($true)
$posSrc = "process main" + [char]0x2985 + [char]0x2986 + " " + [char]0x2192 + " int64 " + [char]0x27E6 + "`n    const int64 x " + [char]0x21A6 + " 42 " + [char]0x00B7 + "`n    yield x " + [char]0x2296 + " 42 " + [char]0x00B7 + "`n" + [char]0x27E7
$negSrc = "process main" + [char]0x2985 + [char]0x2986 + " " + [char]0x2192 + " int64 " + [char]0x27E6 + "`n    const int64 x " + [char]0x21A6 + " 42 " + [char]0x00B7 + "`n    x " + [char]0x2190 + " 99 " + [char]0x00B7 + "`n    yield x " + [char]0x00B7 + "`n" + [char]0x27E7
[System.IO.File]::WriteAllText("TMP\p15_suite\const_pos.ydv", $posSrc, $utf8BomLocal)
[System.IO.File]::WriteAllText("TMP\p15_suite\const_neg.ydv", $negSrc, $utf8BomLocal)

& $qyn TMP\p15_suite\const_pos.ydv -o TMP\p15_suite\const_pos.exe
if ($LASTEXITCODE -ne 0) { throw "const_pos compile failed" }
& .\TMP\p15_suite\const_pos.exe
if ($LASTEXITCODE -ne 0) { throw "const_pos runtime failed" }

$ErrorActionPreference = "Continue"
$negOut = & $qyn TMP\p15_suite\const_neg.ydv -o TMP\p15_suite\const_neg.exe 2>&1 | Out-String
$negRc = $LASTEXITCODE
$ErrorActionPreference = "Stop"
if ($negRc -eq 0) { throw "const_neg should have failed compile!" }
Write-Host "const_pos=PASS const_neg_rc=$negRc"

Write-Host "=== P15 TEST 2: Native AI Framework (.qnmf v1) ==="
& $qyn examples\p15_native_ai_framework.ydv -o TMP\p15_suite\p15_ai.exe
if ($LASTEXITCODE -ne 0) { throw "p15_native_ai_framework compile failed" }
& .\TMP\p15_suite\p15_ai.exe
if ($LASTEXITCODE -ne 0) { throw "p15_native_ai_framework runtime failed" }

Write-Host "=== P15 TEST 3: Quantum-Inspired H_16 + QISA-QNMF ==="
& $qyn examples\p15_quantum_qnmf_hybrid.ydv -o TMP\p15_suite\p15_quantum.exe
if ($LASTEXITCODE -ne 0) { throw "p15_quantum_qnmf_hybrid compile failed" }
& .\TMP\p15_suite\p15_quantum.exe
if ($LASTEXITCODE -ne 0) { throw "p15_quantum_qnmf_hybrid runtime failed" }

Write-Host "=== P15 TEST 4: Cluster Fault Detection & Failover ==="
& $qyn examples\p14_cluster_worker.ydv -o TMP\p15_cluster\p14_worker.exe
if ($LASTEXITCODE -ne 0) { throw "p14_cluster_worker compile failed" }
& $qyn examples\p15_cluster_fault_coord.ydv -o TMP\p15_suite\p15_fault_coord.exe
if ($LASTEXITCODE -ne 0) { throw "p15_cluster_fault_coord compile failed" }
& .\TMP\p15_suite\p15_fault_coord.exe
if ($LASTEXITCODE -ne 0) { throw "p15_cluster_fault_coord runtime failed" }

Write-Host "=== P15 TEST 5: Pure-Native Patent Audit (QEMWV + QEEH) ==="
& $qyn examples\p15_patent_audit_native.ydv -o TMP\p15_suite\p15_patent.exe
if ($LASTEXITCODE -ne 0) { throw "p15_patent_audit_native compile failed" }
& .\TMP\p15_suite\p15_patent.exe
if ($LASTEXITCODE -ne 0) { throw "p15_patent_audit_native runtime failed" }

Write-Host "=== P15 TEST 6: Real-World KV Vault CLI ==="
Remove-Item -Force -ErrorAction SilentlyContinue TMP\p15_vault.db
& $qyn examples\p15_qadav_kv_cli.ydv -o TMP\p15_suite\p15_kv_cli.exe
if ($LASTEXITCODE -ne 0) { throw "p15_qadav_kv_cli compile failed" }
& .\TMP\p15_suite\p15_kv_cli.exe put alpha 42
if ($LASTEXITCODE -ne 0) { throw "kv put 1 failed" }
& .\TMP\p15_suite\p15_kv_cli.exe put beta 99
if ($LASTEXITCODE -ne 0) { throw "kv put 2 failed" }
& .\TMP\p15_suite\p15_kv_cli.exe get beta
if ($LASTEXITCODE -ne 0) { throw "kv get failed" }
& .\TMP\p15_suite\p15_kv_cli.exe verify
if ($LASTEXITCODE -ne 0) { throw "kv verify failed" }
$b = [System.IO.File]::ReadAllBytes("TMP\p15_vault.db")
$b[20] = $b[20] -bxor 1
[System.IO.File]::WriteAllBytes("TMP\p15_vault.db", $b)
$ErrorActionPreference = "Continue"
& .\TMP\p15_suite\p15_kv_cli.exe verify
$kvTamper = $LASTEXITCODE
$ErrorActionPreference = "Stop"
if ($kvTamper -ne 4) { throw "kv tamper should exit 4, got $kvTamper" }

Write-Host "ALL P15 ECOSYSTEM TESTS PASSED"