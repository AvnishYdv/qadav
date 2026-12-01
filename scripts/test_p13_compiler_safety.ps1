$ErrorActionPreference = "Stop"
$rootDir = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
Set-Location $rootDir

$qyn = Join-Path $rootDir "bin\qyn_native.exe"
$tmpDir = Join-Path $rootDir "TMP\p13_compiler"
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

Write-Host "=== P13 COMPILER TYPE INTELLIGENCE & STATIC SAFETY SUITE ===" -ForegroundColor Cyan

# 1. Positive comprehensive test (chained postfix, >>/>>> generics, right-shift, valid move)
$posExe = Join-Path $tmpDir "p13_pos.exe"
& $qyn "examples\p13_compiler_safety_test.ydv" -o $posExe
Assert-Test "P13_1_4_Compile_Pos" ($LASTEXITCODE -eq 0) "exit=$LASTEXITCODE"
if (Test-Path $posExe) {
    $out = (& $posExe) -join ""
    $rc = $LASTEXITCODE
    Assert-Test "P13_1_4_Run_Pos" ($rc -eq 0 -and $out -eq "P13_COMPILER_SAFETY=PASS") "exit=$rc out=$out"
} else { Assert-Test "P13_1_4_Run_Pos" $false "exe missing" }

# 2. Negative tests
$prevEap = $ErrorActionPreference
$ErrorActionPreference = "Continue"

$negCases = @(
    @{ Name = "P13_1_Neg_UnknownFieldAfterIdx"; Code = 8; Src = "record Pt { x = int64 . } process main() -> int64 { array<Pt> pts = [record_init Pt { x = 1 }] . yield pts[0].no_such . }" },
    @{ Name = "P13_1_Neg_FieldOnIntAfterIdx"; Code = 9; Src = "process main() -> int64 { array<int64> a = [1, 2] . yield a[0].x . }" },
    @{ Name = "P13_3_Neg_UseAfterMove"; Code = 16; Src = "process main() -> int64 { array<int64> a = [10, 20] . array<int64> b = move a . yield a[0] . }" },
    @{ Name = "P13_3_Neg_DoubleMove"; Code = 16; Src = "process main() -> int64 { array<int64> a = [10, 20] . array<int64> b = move a . array<int64> c = move a . yield b[0] . }" },
    @{ Name = "P13_3_Neg_UseAfterScope"; Code = 4; Src = "process main() -> int64 { when 1 == 1 { int64 inner = 5 . } yield inner . }" }
)

foreach ($nc in $negCases) {
    $f = Join-Path $tmpDir ($nc.Name + ".ydv")
    [System.IO.File]::WriteAllText($f, $nc.Src, $utf8NoBom)
    $null = & $qyn $f -o (Join-Path $tmpDir ($nc.Name + ".exe")) 2>&1
    Assert-Test $nc.Name ($LASTEXITCODE -eq $nc.Code) ("exit=$LASTEXITCODE (expected $($nc.Code))")
}
$ErrorActionPreference = $prevEap

Remove-Item $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
Write-Host ("=== P13 COMPILER SAFETY SUMMARY: {0} PASSED, {1} FAILED ===" -f $passed, $failed) -ForegroundColor Cyan
if ($failed -gt 0) { exit 1 }
exit 0
