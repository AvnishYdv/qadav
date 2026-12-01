$ErrorActionPreference = "Stop"
$qyn = ".\bin\qyn_native.exe"
New-Item -ItemType Directory -Force -Path TMP\m88_comp | Out-Null

Write-Host "=== M88 TEST 1: Mutable Alias Detection (code=19) ==="
$utf8BomL = New-Object System.Text.UTF8Encoding($true)
$aliasSrc = "process touch" + [char]0x2985 + "array<int64> a " + [char]0x2E34 + " array<int64> b" + [char]0x2986 + " " + [char]0x2192 + " int64 " + [char]0x27E6 + " yield 0 " + [char]0x00B7 + " " + [char]0x27E7 + "`nprocess main" + [char]0x2985 + [char]0x2986 + " " + [char]0x2192 + " int64 " + [char]0x27E6 + "`n    array<int64> xs " + [char]0x21A6 + " [1 " + [char]0x2E34 + " 2] " + [char]0x00B7 + "`n    yield touch" + [char]0x2985 + "xs " + [char]0x2E34 + " xs" + [char]0x2986 + " " + [char]0x00B7 + "`n" + [char]0x27E7
[System.IO.File]::WriteAllText("TMP\m88_comp\alias_neg.ydv", $aliasSrc, $utf8BomL)
$ErrorActionPreference = "Continue"
& $qyn TMP\m88_comp\alias_neg.ydv -o TMP\m88_comp\alias_neg.exe 2>&1 | Out-Null
$aRc = $LASTEXITCODE
$ErrorActionPreference = "Stop"
if ($aRc -ne 19) { throw "Expected code=19 mutable alias error, got $aRc" }
Write-Host "M88_ALIAS_NEG=PASS (rc=19)"

Write-Host "=== M88 TEST 2: Win64 float64 DLL ABI (XMM0..XMM2 -> XMM0) ==="
& $qyn examples\p16_qadav_lib.ydv --dll -o TMP\m88_comp\qadav_math.dll
if ($LASTEXITCODE -ne 0) { throw "DLL compile failed" }
python -c "
import ctypes, os
dll = ctypes.CDLL(os.path.abspath('TMP/m88_comp/qadav_math.dll'))
dll.qdv_fma_f64.argtypes = [ctypes.c_double, ctypes.c_double, ctypes.c_double]
dll.qdv_fma_f64.restype = ctypes.c_double
res = dll.qdv_fma_f64(2.5, 4.0, 1.25)
assert abs(res - 11.25) < 1e-12
print('M88_F64_DLL=PASS', res)
"
if ($LASTEXITCODE -ne 0) { throw "float64 DLL test failed" }

Write-Host "=== M88 TEST 3: Pure-Qadav Schannel TLS 1.2 Server <-> Qadav TLS 1.2 Client ==="
& $qyn examples\m88_tls_server.ydv -o TMP\m88_comp\m88_tls_srv.exe
if ($LASTEXITCODE -ne 0) { throw "m88_tls_server compile failed" }
& $qyn examples\m88_tls_appdata.ydv -o TMP\m88_comp\m88_tls_cli.exe
if ($LASTEXITCODE -ne 0) { throw "m88_tls_appdata compile failed" }
$cert = New-SelfSignedCertificate -DnsName "localhost" -CertStoreLocation "Cert:\CurrentUser\My" -NotAfter (Get-Date).AddDays(1)
try {
    $srvProc = Start-Process -FilePath "TMP\m88_comp\m88_tls_srv.exe" -PassThru -NoNewWindow
    $null = $srvProc.Handle
    for ($w = 0; $w -lt 30; $w++) {
        $listening = [System.Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners() | Where-Object { $_.Port -eq 18944 }
        if ($listening) { break }
        Start-Sleep -Milliseconds 150
    }
    & .\TMP\m88_comp\m88_tls_cli.exe
    $cliRc = $LASTEXITCODE
    [void]$srvProc.WaitForExit(5000)
    $srvRc = if ($srvProc.HasExited) { $srvProc.ExitCode } else { 99 }
    if ($cliRc -ne 0 -or $srvRc -ne 0) { throw "Qadav TLS server/client failed cli=$cliRc srv=$srvRc" }
} finally {
    if ($srvProc -and -not $srvProc.HasExited) { $srvProc.Kill() }
    Remove-Item ("Cert:\CurrentUser\My\" + $cert.Thumbprint) -Force -ErrorAction SilentlyContinue
}

Write-Host "=== M88 TEST 4: Pure-Native Patent Completion (QECMT, EEA, BARAT, QECMA, PCC) ==="
& $qyn examples\m88_patent_completion_test.ydv -I internal\qadav_native -o TMP\m88_comp\m88_pat.exe
if ($LASTEXITCODE -ne 0) { throw "m88_patent_completion_test compile failed" }
& .\TMP\m88_comp\m88_pat.exe
if ($LASTEXITCODE -ne 0) { throw "m88_patent_completion_test runtime failed" }
& $qyn examples\m88_qecma_merkle.ydv -I internal\qadav_native -o TMP\m88_comp\m88_qecma.exe
if ($LASTEXITCODE -ne 0) { throw "m88_qecma_merkle compile failed" }
& .\TMP\m88_comp\m88_qecma.exe
if ($LASTEXITCODE -ne 0) { throw "m88_qecma_merkle runtime failed" }
& $qyn internal\qadav_native\pcc.ydv -o TMP\m88_comp\m88_pcc.exe
if ($LASTEXITCODE -ne 0) { throw "pcc.ydv compile failed" }
& .\TMP\m88_comp\m88_pcc.exe
if ($LASTEXITCODE -ne 0) { throw "pcc.ydv runtime failed" }

Write-Host "ALL M88 COMPLETION TESTS PASSED"