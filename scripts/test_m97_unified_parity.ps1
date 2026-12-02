# scripts/test_m97_unified_parity.ps1
# M97 Unified IR Backend Language-Parity Expansion Test Suite
# Covers: M97-A (strings), M97-B (emit/say), M97-C (array<T>), M97-D (records & fields),
#         differential testing vs --legacy-emitter, negative diagnostics, and bounds safety.

$ErrorActionPreference = 'Continue'
$utf8NoBom = [System.Text.UTF8Encoding]::new($false)
$rootDir   = Resolve-Path (Join-Path $PSScriptRoot '..')
$compiler  = Join-Path $rootDir 'bin\qyn_native.exe'
if (-not (Test-Path $compiler)) { throw "Missing compiler: $compiler" }

$workDir = Join-Path $rootDir 'tmp_m97_test'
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
    # -------------------------------------------------------------------------
    # TEST 1: M97-A & M97-B — Strings (empty, short, long, escaped) + emit/say
    # -------------------------------------------------------------------------
    $s1 = @'
process main() -> int64 {
    text empty = "" .
    text short_s = "OK" .
    text long_s = "Qadav Unified IR Backend M97: 0123456789 ABCDEFGHIJKLMNOPQRSTUVWXYZ!\t[DONE]\n" .
    emit empty .
    emit short_s .
    emit "\n" .
    emit long_s .
    emit "Line1\nLine2\r\n" .
    int64 a = 19 .
    emit a + 23 .
    emit 0 .
    emit -4096 .
    yield 55 .
}
'@
    $p1 = Join-Path $workDir 'm97_ab.ydv'
    [IO.File]::WriteAllText($p1, $s1, $utf8NoBom)
    $c1Ir = (& $compiler $p1 -o (Join-Path $workDir 'm97_ab_ir.exe') 2>&1) -join "`n"
    $b1Ir = $LASTEXITCODE
    $o1Ir = (& (Join-Path $workDir 'm97_ab_ir.exe')) -join "`n"
    $r1Ir = $LASTEXITCODE

    & $compiler --legacy-emitter $p1 -o (Join-Path $workDir 'm97_ab_leg.exe') | Out-Null
    $b1Leg = $LASTEXITCODE
    $o1Leg = (& (Join-Path $workDir 'm97_ab_leg.exe')) -join "`n"
    $r1Leg = $LASTEXITCODE

    Assert-Cond ($b1Ir -eq 0 -and $b1Leg -eq 0 -and $r1Ir -eq 55 -and $r1Leg -eq 55 -and $o1Ir -eq $o1Leg -and $c1Ir -match '\[IR-BACKEND\]') `
        "M97-A/B Strings + emit differential (empty/short/long/escaped/int64)" "b=($b1Ir,$b1Leg) exit=($r1Ir,$r1Leg) outMatch=$($o1Ir -eq $o1Leg)"

    # -------------------------------------------------------------------------
    # TEST 2: M97-C — array<int64>, array<text>, empty array, arr_len, indexing, mutation
    # -------------------------------------------------------------------------
    $s2 = @'
process main() -> int64 {
    array<int64> empty_a = [] .
    array<int64> nums = [10, 20, 30, 40] .
    nums[2] = 35 .
    array<text> words = ["first", "second", "third"] .
    emit words[0] .
    emit ":" .
    emit words[2] .
    emit "\n" .
    emit arr_len(empty_a) .
    emit arr_len(nums) .
    yield nums[0] + nums[1] + nums[2] + nums[3] .
}
'@
    $p2 = Join-Path $workDir 'm97_arr.ydv'
    [IO.File]::WriteAllText($p2, $s2, $utf8NoBom)
    $c2Ir = (& $compiler $p2 -o (Join-Path $workDir 'm97_arr_ir.exe') 2>&1) -join "`n"
    $b2Ir = $LASTEXITCODE
    $o2Ir = (& (Join-Path $workDir 'm97_arr_ir.exe')) -join "`n"
    $r2Ir = $LASTEXITCODE

    & $compiler --legacy-emitter $p2 -o (Join-Path $workDir 'm97_arr_leg.exe') | Out-Null
    $b2Leg = $LASTEXITCODE
    $o2Leg = (& (Join-Path $workDir 'm97_arr_leg.exe')) -join "`n"
    $r2Leg = $LASTEXITCODE

    Assert-Cond ($b2Ir -eq 0 -and $b2Leg -eq 0 -and $r2Ir -eq 105 -and $r2Leg -eq 105 -and $o2Ir -eq $o2Leg -and $c2Ir -match '\[IR-BACKEND\]') `
        "M97-C array<int64> + array<text> + empty + arr_len + mutation differential" "b=($b2Ir,$b2Leg) exit=($r2Ir,$r2Leg) outMatch=$($o2Ir -eq $o2Leg)"

    # -------------------------------------------------------------------------
    # TEST 3: M97-C Bounds Safety — out-of-bounds positive & negative index trap (99)
    # -------------------------------------------------------------------------
    $pOob1 = Join-Path $workDir 'oob_hi.ydv'
    [IO.File]::WriteAllText($pOob1, 'process main() -> int64 { array<int64> a = [1, 2] . yield a[5] . }', $utf8NoBom)
    & $compiler $pOob1 -o (Join-Path $workDir 'oob_hi.exe') | Out-Null
    $bo1 = $LASTEXITCODE
    & (Join-Path $workDir 'oob_hi.exe'); $ro1 = $LASTEXITCODE

    $pOob2 = Join-Path $workDir 'oob_neg.ydv'
    [IO.File]::WriteAllText($pOob2, 'process main() -> int64 { array<int64> a = [1, 2] . yield a[-1] . }', $utf8NoBom)
    & $compiler $pOob2 -o (Join-Path $workDir 'oob_neg.exe') | Out-Null
    $bo2 = $LASTEXITCODE
    & (Join-Path $workDir 'oob_neg.exe'); $ro2 = $LASTEXITCODE

    Assert-Cond ($bo1 -eq 0 -and $ro1 -eq 99 -and $bo2 -eq 0 -and $ro2 -eq 99) `
        "M97-C Array out-of-bounds runtime trap (ExitProcess 99)" "hi=($bo1,$ro1) neg=($bo2,$ro2)"

    # -------------------------------------------------------------------------
    # TEST 4: M97-D — Multiple Records, mixed field types, field access & mutation
    # -------------------------------------------------------------------------
    $s4 = @'
record Vec2 { x = int64 . y = int64 . }
record Tag { name = text . weight = int64 . }
process main() -> int64 {
    Vec2 v = record_init Vec2 { x = 11 . y = 22 . } .
    v.y = 29 .
    Tag t = record_init Tag { name = "VEC-TAG\n" . weight = 10 . } .
    emit t.name .
    emit v.x + v.y .
    yield v.x + v.y + t.weight .
}
'@
    $p4 = Join-Path $workDir 'm97_rec.ydv'
    [IO.File]::WriteAllText($p4, $s4, $utf8NoBom)
    $c4Ir = (& $compiler $p4 -o (Join-Path $workDir 'm97_rec_ir.exe') 2>&1) -join "`n"
    $b4Ir = $LASTEXITCODE
    $o4Ir = (& (Join-Path $workDir 'm97_rec_ir.exe')) -join "`n"
    $r4Ir = $LASTEXITCODE

    & $compiler --legacy-emitter $p4 -o (Join-Path $workDir 'm97_rec_leg.exe') | Out-Null
    $b4Leg = $LASTEXITCODE
    $o4Leg = (& (Join-Path $workDir 'm97_rec_leg.exe')) -join "`n"
    $r4Leg = $LASTEXITCODE

    Assert-Cond ($b4Ir -eq 0 -and $b4Leg -eq 0 -and $r4Ir -eq 50 -and $r4Leg -eq 50 -and $o4Ir -eq $o4Leg -and $c4Ir -match '\[IR-BACKEND\]') `
        "M97-D Multiple records + mixed field types + mutation differential" "b=($b4Ir,$b4Leg) exit=($r4Ir,$r4Leg) outMatch=$($o4Ir -eq $o4Leg)"

    # -------------------------------------------------------------------------
    # TEST 5: Negative Diagnostics (missing record field, type mismatch, malformed)
    # -------------------------------------------------------------------------
    $pNeg1 = Join-Path $workDir 'neg_field.ydv'
    [IO.File]::WriteAllText($pNeg1, 'record Point { x = int64 . } process main() -> int64 { Point p = record_init Point { x = 1 . } . yield p.missing . }', $utf8NoBom)
    & $compiler $pNeg1 -o (Join-Path $workDir 'neg_field.exe') 2>$null | Out-Null
    $rn1 = $LASTEXITCODE

    $pNeg2 = Join-Path $workDir 'neg_syn.ydv'
    [IO.File]::WriteAllText($pNeg2, 'process main() -> int64 { emit @@@ . }', $utf8NoBom)
    & $compiler $pNeg2 -o (Join-Path $workDir 'neg_syn.exe') 2>$null | Out-Null
    $rn2 = $LASTEXITCODE

    Assert-Cond ($rn1 -ne 0 -and -not (Test-Path (Join-Path $workDir 'neg_field.exe')) -and $rn2 -ne 0 -and -not (Test-Path (Join-Path $workDir 'neg_syn.exe'))) `
        "M97 Negative diagnostics reject invalid field & syntax safely" "missingFieldRc=$rn1 syntaxRc=$rn2"
}
finally {
    if (Test-Path $workDir) { Remove-Item -Recurse -Force $workDir -ErrorAction SilentlyContinue }
}

Write-Host "M97_PARITY_SUMMARY passed=$passed failed=$failed"
if ($failed -gt 0) { exit 1 } else { exit 0 }
