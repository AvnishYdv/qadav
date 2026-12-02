# scripts/test_m92_language.ps1
# M92 Comprehensive Language, Generics, Collections, Match Exhaustiveness, For-In & Stress Suite

$ErrorActionPreference = "Continue"
$compiler = "bin/qyn_native.exe"
$pass = 0
$fail = 0

function Check-Test($name, $cond, $detail) {
    if ($cond) {
        Write-Host "[PASS] $name ($detail)"
        $script:pass++
    } else {
        Write-Host "[FAIL] $name ($detail)"
        $script:fail++
    }
}

# 1. Generic functions, records, variants (positive)
$gen_pos = @'
record Box<T> { val = T . }
variant Option<T> { | None . | Some(val = T) . }
process id<T>(T x) -> T { yield x . }
process add_n<T: numeric>(T a, T b) -> T { yield a + b . }
process main() -> int64 {
    int64 a = id<int64>(42) .
    int64 b = id(100) .
    int64 s = add_n(10, 20) .
    float64 sf = add_n<float64>(1.5, 2.5) .
    Box<Box<int64>> nested = record_init Box<Box<int64>> { val = record_init Box<int64> { val = 77 } } .
    Option<int64> o = variant_init Option<int64>(Some = 55) .
    int64 ov = 0 .
    match o { | Some(v) => ov = v . | None => ov = 0 . }
    when a == 42 && b == 100 && s == 30 && nested.val.val == 77 && ov == 55 { yield 0 . }
    yield 1 .
}
'@
[IO.File]::WriteAllText("tmp_m92_gen.ydv", $gen_pos, [Text.UTF8Encoding]::new($false))
& $compiler tmp_m92_gen.ydv -o tmp_m92_gen.exe 2>$null
$crc = $LASTEXITCODE
$rrc = -1
if ($crc -eq 0) { & .\tmp_m92_gen.exe; $rrc = $LASTEXITCODE }
Check-Test "M92-1 Generic fn/record/variant/nested" ($crc -eq 0 -and $rrc -eq 0) "c=$crc r=$rrc"
Remove-Item tmp_m92_gen.* -ErrorAction SilentlyContinue

# 2. Negative compile-time rejections (arity, numeric constraint, inferred mismatch, non-exhaustive match, duplicate arm)
$negs = @(
    @{ Name="M92-2a Generic arity mismatch"; Code=5; Src='process id<T>(T x) -> T { yield x . } process main() -> int64 { yield id<int64, text>(1) . }' },
    @{ Name="M92-2b Numeric bound violation"; Code=10; Src='process add_n<T: numeric>(T a, T b) -> T { yield a + b . } process main() -> int64 { text s = add_n<text>("a", "b") . yield 0 . }' },
    @{ Name="M92-2c Inferred type mismatch"; Code=10; Src='process same<T>(T a, T b) -> T { yield a . } process main() -> int64 { yield same(10, "hi") . }' },
    @{ Name="M92-2d Non-exhaustive match"; Code=22; Src='variant C { | A . | B . | C3 . } process main() -> int64 { C x = variant_init C(A) . int64 r = 0 . match x { | A => r = 1 . | B => r = 2 . } yield r . }' },
    @{ Name="M92-2e Duplicate match arm"; Code=21; Src='variant C { | A . | B . } process main() -> int64 { C x = variant_init C(A) . int64 r = 0 . match x { | A => r = 1 . | A => r = 2 . | B => r = 3 . } yield r . }' }
)
foreach ($n in $negs) {
    [IO.File]::WriteAllText("tmp_m92_neg.ydv", $n.Src, [Text.UTF8Encoding]::new($false))
    $out = & $compiler tmp_m92_neg.ydv -o tmp_m92_neg.exe 2>&1
    Check-Test $n.Name ($LASTEXITCODE -eq $n.Code) "rc=$LASTEXITCODE expected=$($n.Code)"
    Remove-Item tmp_m92_neg.* -ErrorAction SilentlyContinue
}

# 3. Stress test: 500-element Vec<int64> + 200-entry Map<int64, int64> multi-rehash + for-in break/continue
$stress = @'
import vec as v .
import map .
import option .

process main() -> int64 {
    Vec<int64> xs = v.vec_new<int64>() .
    for i in 0..500 {
        v.vec_push<int64>(xs, i) .
    }
    int64 vsum = 0 .
    for x in xs.data {
        when x < 10 { continue . }
        when x >= 20 { break . }
        vsum = vsum + x .
    }
    Map<int64, int64> m = map_new<int64, int64>() .
    for k in 1..201 {
        map_put<int64, int64>(m, k, k * 3) .
    }
    int64 mlen = map_len<int64, int64>(m) .
    int64 m199 = opt_unwrap_or<int64>(map_get<int64, int64>(m, 199), 0) .
    map_remove<int64, int64>(m, 199) .
    int64 has199 = map_has<int64, int64>(m, 199) .
    when v.vec_len<int64>(xs) == 500 && vsum == 145 && mlen == 200 && m199 == 597 && has199 == 0 {
        yield 0 .
    }
    yield 1 .
}
'@
[IO.File]::WriteAllText("tmp_m92_stress.ydv", $stress, [Text.UTF8Encoding]::new($false))
& $compiler tmp_m92_stress.ydv -o tmp_m92_stress.exe -I stdlib 2>$null
$scrc = $LASTEXITCODE
$srrc = -1
if ($scrc -eq 0) { & .\tmp_m92_stress.exe; $srrc = $LASTEXITCODE }
Check-Test "M92-3 Stress 500-Vec + 200-Map rehash + for-in" ($scrc -eq 0 -and $srrc -eq 0) "c=$scrc r=$srrc"
Remove-Item tmp_m92_stress.* -ErrorAction SilentlyContinue

# 4. All 7 M92 real software programs
$apps = Get-ChildItem examples/m92_apps/*.ydv | Sort-Object Name
foreach ($a in $apps) {
    $exe = "tmp_app_$($a.BaseName).exe"
    & $compiler $a.FullName -o $exe -I stdlib 2>$null
    $ac = $LASTEXITCODE
    $ar = -1
    if ($ac -eq 0) { & ".\$exe" >$null 2>&1; $ar = $LASTEXITCODE }
    Check-Test "M92-App $($a.BaseName)" ($ac -eq 0 -and $ar -eq 0) "c=$ac r=$ar"
    Remove-Item $exe -ErrorAction SilentlyContinue
}

# 5. Selfhost parity check
& $compiler selfhost/ast_nodes.ydv --check 2>$null
$sh1 = $LASTEXITCODE
& $compiler selfhost/checker.ydv --check 2>$null
$sh2 = $LASTEXITCODE
Check-Test "M92-Selfhost ast_nodes + checker" ($sh1 -eq 0 -and $sh2 -eq 0) "ast=$sh1 chk=$sh2"

Write-Host "M92_SUITE_SUMMARY: PASS=$pass FAIL=$fail"
if ($fail -gt 0) { exit 1 } else { exit 0 }
