$ErrorActionPreference = "Stop"
$rootDir = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
Set-Location $rootDir

$qyn = Join-Path $rootDir "bin\qyn_native.exe"
$tmpDir = Join-Path $rootDir "TMP\p13_security"
if (Test-Path $tmpDir) { Remove-Item $tmpDir -Recurse -Force }
New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null

$passed = 0
$failed = 0

function Assert-Test($name, $cond, $detail) {
    if ($cond) {
        Write-Host ("  [PASS] {0}: {1}" -f $name, $detail) -ForegroundColor Green
        $script:passed++
    } else {
        Write-Host ("  [FAIL] {0}: {1}" -f $name, $detail) -ForegroundColor Red
        $script:failed++
    }
}

Write-Host "=== P13 NATIVE WINDOWS SECURITY & WOTS CRYPTO SUITE ===" -ForegroundColor Cyan

# 1. P13.6 Real 34-chain WOTS (SHA3-256)
$wotsExe = Join-Path $tmpDir "p13_wots.exe"
& $qyn "examples\p13_wots_test.ydv" -I "internal\qadav_native" -o $wotsExe
Assert-Test "P13_6_Compile_WOTS" ($LASTEXITCODE -eq 0) "exit=$LASTEXITCODE"
if (Test-Path $wotsExe) {
    $wOut = (& $wotsExe) -join ""
    $wRc = $LASTEXITCODE
    Assert-Test "P13_6_Run_WOTS_Vectors" ($wRc -eq 0) "exit=$wRc out=$wOut"
} else { Assert-Test "P13_6_Run_WOTS_Vectors" $false "exe missing" }

# 2. P13.5 Native Windows Schannel TLS Handshake + Certificate Rejection Test
$tlsExe = Join-Path $tmpDir "p13_tls.exe"
& $qyn "examples\p13_schannel_tls_test.ydv" -o $tlsExe
Assert-Test "P13_5_Compile_SchannelTLS" ($LASTEXITCODE -eq 0) "exit=$LASTEXITCODE"

if (Test-Path $tlsExe) {
    # Launch ephemeral local .NET TLS server with self-signed cert in background job
    $srvJob = Start-Job -ScriptBlock {
        $cert = New-SelfSignedCertificate -DnsName "localhost" -CertStoreLocation "Cert:\CurrentUser\My" -NotAfter (Get-Date).AddDays(1)
        try {
            $listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, 18943)
            $listener.Start()
            $client = $listener.AcceptTcpClient()
            $ssl = [System.Net.Security.SslStream]::new($client.GetStream(), $false)
            try { $ssl.AuthenticateAsServer($cert, $false, [System.Security.Authentication.SslProtocols]::Tls12, $false) } catch {}
            $ssl.Close()
            $client.Close()
            $listener.Stop()
        } finally {
            Remove-Item ("Cert:\CurrentUser\My\" + $cert.Thumbprint) -Force -ErrorAction SilentlyContinue
        }
    }
    # Wait up to 8s for listener port 18943 to open (without consuming AcceptTcpClient)
    for ($w = 0; $w -lt 40; $w++) {
        $listening = [System.Net.NetworkInformation.IPGlobalProperties]::GetIPGlobalProperties().GetActiveTcpListeners() | Where-Object { $_.Port -eq 18943 }
        if ($listening) { break }
        Start-Sleep -Milliseconds 200
    }
    $tlsOut = (& $tlsExe) -join ""
    $tlsRc = $LASTEXITCODE
    Wait-Job $srvJob -Timeout 5 | Out-Null
    Remove-Job $srvJob -Force -ErrorAction SilentlyContinue
    Assert-Test "P13_5_Run_SchannelTLS" ($tlsRc -eq 0) "exit=$tlsRc out=$tlsOut"
} else {
    Assert-Test "P13_5_Run_SchannelTLS" $false "exe missing"
}

Remove-Item $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
Write-Host ("=== P13 NATIVE SECURITY SUMMARY: {0} PASSED, {1} FAILED ===" -f $passed, $failed) -ForegroundColor Cyan
if ($failed -gt 0) { exit 1 }
exit 0
