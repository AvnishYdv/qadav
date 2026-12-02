# scripts/test_m99_variant_match_and_fixes.ps1
# M99 Test Suite: Unified IR variant/match parity, stdlib/csv.ydv, bootstrap gate & diagnostics
$ErrorActionPreference = 'Continue'
$utf8NoBom = [System.Text.UTF8Encoding]::new($false)
$rootDir   = Resolve-Path (Join-Path $PSScriptRoot '..')
$compiler  = Join-Path $rootDir 'bin\qyn_native.exe'
if (-not (Test-Path $compiler)) { throw "Missing compiler: $compiler" }

$workDir = Join-Path $rootDir 'tmp_m99_test'
New-Item -ItemType Directory -Path $workDir -Force | Out-Null

$passed = 0
$failed = 0

function Assert-Cond($cond, $name, $detail) {
    if ($cond) {
        Write-Host "[PASS] $name ($detail)"
        $script:passed++
    } else {
        Write-Host "[FAIL] $name ($detail)"
        $script:failed++
    }
}

try {
    # TEST 1: variant & match (0-arg, 1-arg, 2-arg payloads, differential)
    $s1 = @'
variant Shape {
    | Circle(r = int64)
    | Rect(w = int64, h = int64)
    | Empty
}

process area(Shape s) -> int64 {
    int64 out = 0 .
    match s {
        | Circle(r) => { out = r * r * 3 . }
        | Rect(w, h) => { out = w * h . }
        | Empty => { out = 1 . }
    }
    yield out .
}

process main() -> int64 {
    Shape c = variant_init Shape(Circle = 4) .
    Shape r = variant_init Shape(Rect = 5, 6) .
    Shape e = variant_init Shape(Empty) .
    int64 total = area(c) + area(r) + area(e) .
    emit total .
    yield total .
}
'@
    $f1 = Join-Path $workDir 't1_var.ydv'
    [System.IO.File]::WriteAllText($f1, $s1, $utf8NoBom)
    $e1_ir = Join-Path $workDir 't1_ir.exe'
    $e1_lg = Join-Path $workDir 't1_lg.exe'
    & $compiler $f1 --ir-backend -o $e1_ir | Out-Null; $b1_ir = $LASTEXITCODE
    & $compiler $f1 --legacy-emitter -o $e1_lg | Out-Null; $b1_lg = $LASTEXITCODE
    $o1_ir = ""; $rc1_ir = -1; $o1_lg = ""; $rc1_lg = -1
    if ($b1_ir -eq 0 -and (Test-Path $e1_ir)) { $o1_ir = (& $e1_ir | Out-String).Trim(); $rc1_ir = $LASTEXITCODE }
    if ($b1_lg -eq 0 -and (Test-Path $e1_lg)) { $o1_lg = (& $e1_lg | Out-String).Trim(); $rc1_lg = $LASTEXITCODE }
    Assert-Cond ($b1_ir -eq 0 -and $b1_lg -eq 0 -and $rc1_ir -eq 79 -and $rc1_lg -eq 79 -and $o1_ir -eq $o1_lg) "M99 TEST 1: variant/match (0/1/2-arg) differential" "b=($b1_ir,$b1_lg) exit=($rc1_ir,$rc1_lg) outMatch=$($o1_ir -eq $o1_lg)"

    # TEST 2: variant with text payload + wildcard _ arm (differential)
    $s2 = @'
variant Msg {
    | Text(s = text)
    | Code(n = int64)
    | Ping
}

process main() -> int64 {
    Msg m1 = variant_init Msg(Text = "M99-OK") .
    Msg m2 = variant_init Msg(Ping) .
    int64 res = 0 .
    match m1 {
        | Text(txt) => { emit txt . emit "\n" . res = res + 10 . }
        | _ => { res = res + 1 . }
    }
    match m2 {
        | Text(t2) => { res = res + 2 . }
        | _ => { res = res + 32 . }
    }
    yield res .
}
'@
    $f2 = Join-Path $workDir 't2_wild.ydv'
    [System.IO.File]::WriteAllText($f2, $s2, $utf8NoBom)
    $e2_ir = Join-Path $workDir 't2_ir.exe'
    $e2_lg = Join-Path $workDir 't2_lg.exe'
    & $compiler $f2 --ir-backend -o $e2_ir | Out-Null; $b2_ir = $LASTEXITCODE
    & $compiler $f2 --legacy-emitter -o $e2_lg | Out-Null; $b2_lg = $LASTEXITCODE
    $o2_ir = ""; $rc2_ir = -1; $o2_lg = ""; $rc2_lg = -1
    if ($b2_ir -eq 0 -and (Test-Path $e2_ir)) { $o2_ir = (& $e2_ir | Out-String).Trim(); $rc2_ir = $LASTEXITCODE }
    if ($b2_lg -eq 0 -and (Test-Path $e2_lg)) { $o2_lg = (& $e2_lg | Out-String).Trim(); $rc2_lg = $LASTEXITCODE }
    Assert-Cond ($b2_ir -eq 0 -and $b2_lg -eq 0 -and $rc2_ir -eq 42 -and $rc2_lg -eq 42 -and $o2_ir -eq $o2_lg) "M99 TEST 2: variant text payload + wildcard _ differential" "b=($b2_ir,$b2_lg) exit=($rc2_ir,$rc2_lg) outMatch=$($o2_ir -eq $o2_lg)"

    # TEST 3: stdlib/csv.ydv Unified IR compilation & execution
    $s3 = @'
import csv .

process main() -> int64 {
    text row = "12,-7,35,100" .
    int64 nf = csv_count_fields(row) .
    int64 c0 = csv_parse_int_field(row, 0) .
    int64 c1 = csv_parse_int_field(row, 1) .
    int64 c2 = csv_parse_int_field(row, 2) .
    int64 ans = nf + c0 + c1 + c2 .
    emit ans .
    yield ans .
}
'@
    $f3 = Join-Path $workDir 't3_csv.ydv'
    [System.IO.File]::WriteAllText($f3, $s3, $utf8NoBom)
    $e3_ir = Join-Path $workDir 't3_ir.exe'
    $e3_lg = Join-Path $workDir 't3_lg.exe'
    & $compiler $f3 -o $e3_ir | Out-Null; $b3_ir = $LASTEXITCODE
    & $compiler $f3 --legacy-emitter -o $e3_lg | Out-Null; $b3_lg = $LASTEXITCODE
    $o3_ir = ""; $rc3_ir = -1; $o3_lg = ""; $rc3_lg = -1
    if ($b3_ir -eq 0 -and (Test-Path $e3_ir)) { $o3_ir = (& $e3_ir | Out-String).Trim(); $rc3_ir = $LASTEXITCODE }
    if ($b3_lg -eq 0 -and (Test-Path $e3_lg)) { $o3_lg = (& $e3_lg | Out-String).Trim(); $rc3_lg = $LASTEXITCODE }
    Assert-Cond ($b3_ir -eq 0 -and $b3_lg -eq 0 -and $rc3_ir -eq 44 -and $rc3_lg -eq 44 -and $o3_ir -eq $o3_lg) "M99 TEST 3: stdlib/csv.ydv native compilation & execution" "b=($b3_ir,$b3_lg) exit=($rc3_ir,$rc3_lg) outMatch=$($o3_ir -eq $o3_lg)"

    # TEST 4: Bootstrap gate enforces Stage1==Stage2==Stage3 ($match123)
    $bootText = Get-Content (Join-Path $rootDir 'scripts\bootstrap.ps1') -Raw
    Assert-Cond ($bootText -match 'if \(-not \$match123\)') "M99 TEST 4: bootstrap.ps1 enforces match123" "match123_gate_present"

    # TEST 5: Negative diagnostic on unknown match variant case
    $s5 = @'
variant Opt { | Some(v = int64) | None }
process main() -> int64 {
    Opt x = variant_init Opt(Some = 1) .
    match x {
        | Bogus(z) => { yield z . }
    }
    yield 0 .
}
'@
    $f5 = Join-Path $workDir 't5_neg.ydv'
    [System.IO.File]::WriteAllText($f5, $s5, $utf8NoBom)
    $e5 = Join-Path $workDir 't5_neg.exe'
    & $compiler $f5 --ir-backend -o $e5 | Out-Null; $b5 = $LASTEXITCODE
    Assert-Cond ($b5 -eq 8 -and -not (Test-Path $e5)) "M99 TEST 5: invalid match case rejected safely" "rc=$b5"
}
finally {
    Remove-Item -Path $workDir -Recurse -Force -ErrorAction SilentlyContinue
}

Write-Host "M99 Parity & Fixes Summary: passed=$passed failed=$failed"
if ($failed -gt 0) { exit 1 }
exit 0
