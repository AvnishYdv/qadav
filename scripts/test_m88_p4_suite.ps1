# scripts/test_m88_p4_suite.ps1
# M88-P4 Language Completeness & Full Self-Hosting Native Regression Suite
# Tests: Gate 1 (Records), Gate 2 (Text/.rdata), Gate 3 (Native Imports), Gate 4 (Emit), Gate 6 (Bootstrap)

$ErrorActionPreference = "Stop"
$rootDir = Resolve-Path (Join-Path $PSScriptRoot "..")
$tmpDir = Join-Path $rootDir "TMP\m88_p4_suite"
$origLoc = Get-Location

try {
    if (Test-Path $tmpDir) { Remove-Item -Recurse -Force $tmpDir }
    New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null

    Write-Host "================================================================================" -ForegroundColor Cyan
    Write-Host "  M88-P4: LANGUAGE COMPLETENESS & SELF-HOSTING NATIVE VERIFICATION SUITE" -ForegroundColor Cyan
    Write-Host "================================================================================" -ForegroundColor Cyan

    # Stage 1 (bin/qyn_native.exe) -> Stage 2 -> Stage 3 (100% Qadav-native, zero bin/qyn.exe/clang/lld)
    $s1 = Join-Path $rootDir "bin\qyn_native.exe"
    $s2 = Join-Path $tmpDir "stage2.exe"
    $s3 = Join-Path $tmpDir "stage3.exe"
    $srcPath = Join-Path $rootDir "compiler\qyn_native.ydv"

    if (-not (Test-Path $s1)) { throw "Missing bin\qyn_native.exe" }
    & $s1 $srcPath -o $s2
    if ($LASTEXITCODE -ne 0) { throw "Stage 1 -> Stage 2 failed rc=$LASTEXITCODE" }
    & $s2 $srcPath -o $s3
    if ($LASTEXITCODE -ne 0) { throw "Stage 2 -> Stage 3 failed rc=$LASTEXITCODE" }

    Set-Location $tmpDir
    $passed = 0; $failed = 0

    function Assert-CompileRun([string]$name, [string]$src, [int]$expectedExit, [string]$expectedOut = $null) {
        $inF = Join-Path $tmpDir "in_$name.ydv"
        $outF = Join-Path $tmpDir "out_$name.exe"
        [System.IO.File]::WriteAllText($inF, $src, [System.Text.UTF8Encoding]::new($false))
        cmd.exe /c "`"$s3`" --stdin < `"$inF`" > `"$outF`""
        if ($LASTEXITCODE -ne 0) {
            Write-Host "  [FAIL] $name (Compile rc=$LASTEXITCODE)" -ForegroundColor Red
            $script:failed++; return
        }
        $out = (& $outF) -join "`n"
        $rc = $LASTEXITCODE
        if ($rc -ne $expectedExit) {
            Write-Host "  [FAIL] $name (exit=$rc expected=$expectedExit)" -ForegroundColor Red
            $script:failed++; return
        }
        if ($null -ne $expectedOut -and $out.Trim() -ne $expectedOut.Trim()) {
            Write-Host "  [FAIL] $name (out='$out' expected='$expectedOut')" -ForegroundColor Red
            $script:failed++; return
        }
        Write-Host "  [PASS] $name -> exit=$rc" -ForegroundColor Green
        $script:passed++
    }

    function Assert-CompileFail([string]$name, [string]$src, [int]$expectedRc) {
        $inF = Join-Path $tmpDir "neg_$name.ydv"
        $outF = Join-Path $tmpDir "neg_$name.exe"
        [System.IO.File]::WriteAllText($inF, $src, [System.Text.UTF8Encoding]::new($false))
        cmd.exe /c "`"$s3`" --stdin < `"$inF`" > `"$outF`""
        $rc = $LASTEXITCODE
        if ($rc -eq $expectedRc) {
            Write-Host "  [PASS] $name (trapped rc=$rc)" -ForegroundColor Green
            $script:passed++
        } else {
            Write-Host "  [FAIL] $name (rc=$rc expected=$expectedRc)" -ForegroundColor Red
            $script:failed++
        }
    }

    # Gate 4: Real Emit
    Assert-CompileRun "Gate4_Emit_Int64" "process main() { emit 0 . emit 42 . emit -12345 . emit (-9223372036854775807 - 1) . yield 0 . }" 0 "0`n42`n-12345`n-9223372036854775808"

    # Gate 2: Text / Strings (.rdata, escapes, UTF-8, params)
    Assert-CompileRun "Gate2_Text_UTF8" @"
process greet(text s) { emit s . yield 0 . }
process main() {
    text msg = "Hello \"Qadav\"!\n" .
    emit msg .
    emit "UTF8: नमस्ते αβγ\n" .
    greet("FromParam\n") .
    yield 0 .
}
"@ 0 "Hello `"Qadav`"!`nUTF8: नमस्ते αβγ`nFromParam"

    # Gate 1: Records (record_demo, nested, field store, params/returns, diagnostics)
    $recDemo = [System.IO.File]::ReadAllText((Join-Path $rootDir "examples\record_demo.ydv"), [System.Text.Encoding]::UTF8)
    Assert-CompileRun "Gate1_Record_Demo" $recDemo 0 "IDENThello42"
    Assert-CompileRun "Gate1_Record_Nested" @"
record Inner { x = int64 . y = int64 . }
record Outer { inr = Inner . tag = text . }
process make_inner(int64 a, int64 b) -> Inner {
    yield record_init Inner { x = a, y = b } .
}
process sum_outer(Outer o) -> int64 {
    yield o.inr.x + o.inr.y .
}
process main() {
    Inner i1 = make_inner(10, 20) .
    i1.x = 22 .
    Outer o1 = record_init Outer { inr = i1, tag = "OK\n" } .
    emit o1.tag .
    yield sum_outer(o1) .
}
"@ 42 "OK"
    Assert-CompileFail "Gate1_Neg_UnknownRec" "process main() { yield record_init NoSuch { a = 1 } . }" 7
    Assert-CompileFail "Gate1_Neg_UnknownFld" "record P { x = int64 . } process main() { P p = record_init P { y = 1 } . yield 0 . }" 8
    Assert-CompileFail "Gate1_Neg_DupFld"     "record P { x = int64 . x = int64 . } process main() { yield 0 . }" 3
    Assert-CompileFail "Gate1_Neg_BadAccess"  "process main() { int64 a = 5 . yield a.x . }" 9
    Assert-CompileFail "Gate1_Neg_TypeMis"    "record P { x = int64 . } process main() { P p = record_init P { x = `"hi`" } . yield 0 . }" 10

    # Gate 3: Native Multi-Module Imports
    [System.IO.File]::WriteAllText("$tmpDir\ModA.ydv", "module ModA`nrecord Point { x = int64 . y = int64 . }`nexport process make_pt(int64 a, int64 b) -> Point { yield record_init Point { x = a, y = b } . }", [System.Text.UTF8Encoding]::new($false))
    [System.IO.File]::WriteAllText("$tmpDir\ModB.ydv", "module ModB`nimport ModA`nexport process sum_pt(Point p) -> int64 { yield p.x + p.y . }", [System.Text.UTF8Encoding]::new($false))
    Assert-CompileRun "Gate3_MultiMod" "module App`nimport ModA`nimport ModB`nprocess main() {`n    Point pt = ModA.make_pt(19, 23) .`n    emit `"MultiMod OK\n`" .`n    yield sum_pt(pt) .`n}" 42 "MultiMod OK"
    Assert-CompileFail "Gate3_Neg_MissingMod" "import NoSuchMod`nprocess main() { yield 0 . }" 12
    [System.IO.File]::WriteAllText("$tmpDir\CycA.ydv", "import CycB`nprocess fa() { yield 1 . }", [System.Text.UTF8Encoding]::new($false))
    [System.IO.File]::WriteAllText("$tmpDir\CycB.ydv", "import CycA`nprocess fb() { yield 2 . }", [System.Text.UTF8Encoding]::new($false))
    Assert-CompileFail "Gate3_Neg_Circular" "import CycA`nprocess main() { yield 0 . }" 11
    [System.IO.File]::WriteAllText("$tmpDir\DupMod.ydv", "export process foo() { yield 1 . }", [System.Text.UTF8Encoding]::new($false))
    Assert-CompileFail "Gate3_Neg_DupSym" "import DupMod`nprocess foo() { yield 2 . }`nprocess main() { yield 0 . }" 3

    Write-Host "`n================================================================================" -ForegroundColor Cyan
    Write-Host "  M88-P4 SUITE SUMMARY: $passed PASSED, $failed FAILED" -ForegroundColor $(if ($failed -eq 0) { "Green" } else { "Red" })
    Write-Host "================================================================================" -ForegroundColor Cyan
    if ($failed -ne 0) { exit 1 }
} finally {
    Set-Location $origLoc
    if (Test-Path $tmpDir) { Remove-Item -Recurse -Force $tmpDir -ErrorAction SilentlyContinue }
}
