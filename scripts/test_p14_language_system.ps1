$ErrorActionPreference = "Stop"
$rootDir = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
Set-Location $rootDir

$qyn = Join-Path $rootDir "bin\qyn_native.exe"
$tmpDir = Join-Path $rootDir "TMP\p14_lang"
if (Test-Path $tmpDir) { Remove-Item $tmpDir -Recurse -Force }
New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null

$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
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

Write-Host "=== P14.1-P14.3 LANGUAGE & PEEPHOLE OPTIMIZATION SUITE ===" -ForegroundColor Cyan

$src = @"
process calc_shl(int64 x) -> int64 {
    int64 c = 100 + 200 * 3 - 50 .
    int64 y = x * 8 .
    yield y + c .
}
process main() -> int64 {
    yield calc_shl(5) .
}
"@
$ydv = Join-Path $tmpDir "opt_test.ydv"
$exe = Join-Path $tmpDir "opt_test.exe"
[System.IO.File]::WriteAllText($ydv, $src, $utf8NoBom)
& $qyn $ydv -o $exe
Assert-Test "P14_3_Compile_Peephole" ($LASTEXITCODE -eq 0) "exit=$LASTEXITCODE"

if (Test-Path $exe) {
    & $exe
    Assert-Test "P14_3_Run_Peephole" ($LASTEXITCODE -eq 690) "exit=$LASTEXITCODE (expected 5*8 + 650 = 690)"
    $b = [System.IO.File]::ReadAllBytes($exe)
    # Check for folded constant 650 (0x028A = 8A 02 00 00) and shl rax, 3 (48 C1 E0 03)
    function Find-Seq($hay, $pat) {
        for ($i = 512; $i -lt 524800 - $pat.Length; $i++) {
            $ok = $true
            for ($j = 0; $j -lt $pat.Length; $j++) { if ($hay[$i + $j] -ne $pat[$j]) { $ok = $false; break } }
            if ($ok) { return $i }
        }
        return -1
    }
    $offFold = Find-Seq $b @(0x48, 0xB8, 0x8A, 0x02, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00)
    $offShl  = Find-Seq $b @(0x48, 0xC1, 0xE0, 0x03)
    Assert-Test "P14_3_ConstFold_Bytes" ($offFold -ge 512) ("mov rax, 650 at offset $offFold")
    Assert-Test "P14_3_StrengthRed_SHL3" ($offShl -ge 512) ("shl rax, 3 (48 C1 E0 03) at offset $offShl")
}

Remove-Item $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
Write-Host ("=== P14 LANGUAGE & OPT SUMMARY: {0} PASSED, {1} FAILED ===" -f $passed, $failed) -ForegroundColor Cyan
if ($failed -gt 0) { exit 1 }
exit 0
