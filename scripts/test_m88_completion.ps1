$ErrorActionPreference = "Stop"
$qyn = ".\bin\qyn_native.exe"
New-Item -ItemType Directory -Force -Path TMP\m88_comp | Out-Null

Write-Host "=== M88 TEST 1: Win64 float64 DLL ABI (XMM0..XMM2 -> XMM0) ==="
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

Write-Host "=== M88 TEST 2: Schannel TLS 1.2 EncryptMessage + DecryptMessage Roundtrip ==="
& $qyn examples\m88_tls_appdata.ydv -o TMP\m88_comp\m88_tls.exe
if ($LASTEXITCODE -ne 0) { throw "m88_tls_appdata compile failed" }
$srvJob = Start-Job -ScriptBlock {
    $cert = New-SelfSignedCertificate -DnsName "localhost" -CertStoreLocation "Cert:\CurrentUser\My" -NotAfter (Get-Date).AddDays(1)
    try {
        $listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, 18944)
        $listener.Start()
        $client = $listener.AcceptTcpClient()
        $ssl = [System.Net.Security.SslStream]::new($client.GetStream(), $false)
        $ssl.AuthenticateAsServer($cert, $false, [System.Security.Authentication.SslProtocols]::Tls12, $false)
        $buf = New-Object byte[] 64
        $n = $ssl.Read($buf, 0, 64)
        $txt = [System.Text.Encoding]::ASCII.GetString($buf, 0, $n)
        if ($txt -eq "PING_TLS") {
            $resp = [System.Text.Encoding]::ASCII.GetBytes("PONG_TLS")
            $ssl.Write($resp, 0, $resp.Length)
            $ssl.Flush()
        }
        Start-Sleep -Milliseconds 100
        $ssl.Close()
        $client.Close()
        $listener.Stop()
    } finally {
        Remove-Item ("Cert:\CurrentUser\My\" + $cert.Thumbprint) -Force -ErrorAction SilentlyContinue
    }
}
for ($w = 0; $w -lt 40; $w++) {
    $listening = [System.Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners() | Where-Object { $_.Port -eq 18944 }
    if ($listening) { break }
    Start-Sleep -Milliseconds 200
}
& .\TMP\m88_comp\m88_tls.exe
$tlsRc = $LASTEXITCODE
Wait-Job $srvJob -Timeout 5 | Out-Null
Remove-Job $srvJob -Force -ErrorAction SilentlyContinue
if ($tlsRc -ne 0) { throw "TLS app-data roundtrip failed rc=$tlsRc" }

Write-Host "=== M88 TEST 3: Pure-Native Patent Completion (QECMT, EEA, BARAT) ==="
& $qyn examples\m88_patent_completion_test.ydv -I internal\qadav_native -o TMP\m88_comp\m88_pat.exe
if ($LASTEXITCODE -ne 0) { throw "m88_patent_completion_test compile failed" }
& .\TMP\m88_comp\m88_pat.exe
if ($LASTEXITCODE -ne 0) { throw "m88_patent_completion_test runtime failed" }

Write-Host "ALL M88 COMPLETION TESTS PASSED"