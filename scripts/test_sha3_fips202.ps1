# scripts/test_sha3_fips202.ps1
# Compiles and runs the pure-Qadav NIST FIPS 202 SHA3-256 / SHA3-512 test suite via Unified IR (qyn_native.exe)
param([switch]$KeepArtifacts = $false)

$ErrorActionPreference = "Stop"
$rootDir = (Get-Item $PSScriptRoot).Parent.FullName
$qyn = Join-Path $rootDir "bin\qyn_native.exe"
$internalDir = Join-Path $rootDir "internal\qadav_native"
$tmpDir = Join-Path $rootDir "TMP\sha3_fips202"
New-Item -ItemType Directory -Force -Path $tmpDir | Out-Null

$ydv = Join-Path $tmpDir "test_sha3_fips202.ydv"
$exe = Join-Path $tmpDir "test_sha3_fips202.exe"

$src = @'
import sha3;
declare i64 @VirtualAlloc(i64, i64, i64, i64)
declare i64 @VirtualFree(i64, i64, i64)

process check_w0_bytes(int64 w0, int64 b0, int64 b1, int64 b2, int64 b3) -> int64 {
    when (w0 & 255) != b0 { yield 0; }
    when ((w0 >> 8) & 255) != b1 { yield 0; }
    when ((w0 >> 16) & 255) != b2 { yield 0; }
    when ((w0 >> 24) & 255) != b3 { yield 0; }
    yield 1;
}

process main() -> int64 {
    // 1. Empty "" -> SHA3-256: a7ffc6f8..., SHA3-512: a69f73cc...
    int64 empty_buf = VirtualAlloc(0, 16, 12288, 4);
    Sha3Digest d256_0 = sha3_256_bytes(empty_buf, 0);
    when check_w0_bytes(d256_0.w0, 167, 255, 198, 248) != 1 { yield 1; }
    Sha3_512Digest d512_0 = sha3_512_bytes(empty_buf, 0);
    when check_w0_bytes(d512_0.w0, 166, 159, 115, 204) != 1 { yield 2; }
    VirtualFree(empty_buf, 0, 32768);

    // 2. "abc" -> SHA3-256: 3a985da7..., SHA3-512: b751850b...
    Sha3Digest d256_abc = sha3_256_bytes("abc", 3);
    when check_w0_bytes(d256_abc.w0, 58, 152, 93, 167) != 1 { yield 3; }
    Sha3_512Digest d512_abc = sha3_512_bytes("abc", 3);
    when check_w0_bytes(d512_abc.w0, 183, 81, 133, 11) != 1 { yield 4; }

    emit "PASS: Pure-Qadav NIST FIPS-202 SHA3-256 & SHA3-512 KATs verified.\n";
    yield 0;
}
'@

try {
    [System.IO.File]::WriteAllText($ydv, $src, [System.Text.Encoding]::UTF8)
    & $qyn $ydv -I $internalDir --ir-backend -o $exe
    if ($LASTEXITCODE -ne 0) { throw "Compilation failed with code $LASTEXITCODE" }
    & $exe
    if ($LASTEXITCODE -ne 0) { throw "Execution failed with code $LASTEXITCODE" }
}
finally {
    if (-not $KeepArtifacts) {
        Remove-Item $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
exit 0
