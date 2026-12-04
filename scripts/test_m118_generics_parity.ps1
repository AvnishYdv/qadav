$ErrorActionPreference = "Stop"
$Root = (Resolve-Path "$PSScriptRoot\..").Path
Set-Location $Root
$Compiler = Join-Path $Root "bin\qyn_native.exe"
$Stdlib = Join-Path $Root "stdlib"
$Tmp = Join-Path $Root "TMP\m118_generics"
if (Test-Path $Tmp) { Remove-Item $Tmp -Recurse -Force }
New-Item -ItemType Directory -Force -Path $Tmp | Out-Null

$passed = 0
$failed = 0

function Run-Pos {
    param([string]$Name, [string]$Code, [int]$ExpectedExit = 0)
    $ydv = Join-Path $Tmp "$Name.ydv"
    $exe = Join-Path $Tmp "$Name.exe"
    [System.IO.File]::WriteAllText($ydv, $Code, [System.Text.Encoding]::UTF8)
    $ErrorActionPreference = "Continue"
    $out = & $Compiler $ydv -I $Stdlib --ir-backend -o $exe 2>&1
    $rc = $LASTEXITCODE
    $ErrorActionPreference = "Stop"
    if ($rc -ne 0) {
        Write-Host "[FAIL] $Name compile rc=$rc : $out" -ForegroundColor Red
        $script:failed++
        return
    }
    $ErrorActionPreference = "Continue"
    $run = & $exe 2>&1
    $rrc = $LASTEXITCODE
    $ErrorActionPreference = "Stop"
    if ($rrc -ne $ExpectedExit) {
        Write-Host "[FAIL] $Name run rc=$rrc (expected $ExpectedExit) : $run" -ForegroundColor Red
        $script:failed++
        return
    }
    Write-Host "[PASS] $Name (rc=$rrc) $($run | Out-String)".Trim() -ForegroundColor Green
    $script:passed++
}

function Run-Neg {
    param([string]$Name, [string]$Code, [int]$ExpectedCompileRc)
    $ydv = Join-Path $Tmp "$Name.ydv"
    $exe = Join-Path $Tmp "$Name.exe"
    [System.IO.File]::WriteAllText($ydv, $Code, [System.Text.Encoding]::UTF8)
    $ErrorActionPreference = "Continue"
    $out = & $Compiler $ydv -I $Stdlib --ir-backend -o $exe 2>&1
    $rc = $LASTEXITCODE
    $ErrorActionPreference = "Stop"
    if ($rc -ne $ExpectedCompileRc) {
        Write-Host "[FAIL] $Name compile rc=$rc (expected $ExpectedCompileRc) : $out" -ForegroundColor Red
        $script:failed++
        return
    }
    Write-Host "[PASS] $Name rejected as expected (rc=$rc)" -ForegroundColor Green
    $script:passed++
}

# 1. Generic record<T> with int64, float64, text, array<float64> + function arg
Run-Pos -Name "GEN_01_Record_MultiType" -Code @'
record Box<T> {
    val = T;
}

process get_fbox_double(Box<float64> b) -> float64 {
    float64 v = b.val;
    yield v * 2.0;
}

process main() -> int64 {
    Box<int64> bi = record_init Box<int64> { val = 42 };
    Box<float64> bf = record_init Box<float64> { val = 3.5 };
    Box<text> bt = record_init Box<text> { val = "qadav" };
    array<float64> arr = [1.25, 2.75];
    Box<array<float64>> ba = record_init Box<array<float64>> { val = arr };

    when bi.val != 42 { yield 1; }
    when get_fbox_double(bf) != 7.0 { yield 2; }
    when bt.val != "qadav" { yield 3; }
    array<float64> got_a = ba.val;
    when got_a[1] != 2.75 { yield 4; }
    emit "GEN_01_OK";
    yield 0;
}
'@

# 2. 2-param generic record Pair<K, V> + nested Box<Box<int64>> (testing >> token)
Run-Pos -Name "GEN_02_Pair_And_Nested" -Code @'
record Box<T> {
    val = T;
}

record Pair<K, V> {
    key = K;
    value = V;
}

process main() -> int64 {
    Pair<int64, float64> p = record_init Pair<int64, float64> { key = 7, value = 2.5 };
    when p.key != 7 || p.value != 2.5 { yield 1; }

    Box<int64> inner = record_init Box<int64> { val = 99 };
    Box<Box<int64> > outer = record_init Box<Box<int64> > { val = inner };
    Box<int64> unwrapped = outer.val;
    when unwrapped.val != 99 { yield 2; }
    emit "GEN_02_OK";
    yield 0;
}
'@

# 3. Generic variant<T> with int64, float64 + match payload extraction
Run-Pos -Name "GEN_03_Variant_Match" -Code @'
variant Opt<T> {
    | Some(val = T)
    | None
}

process main() -> int64 {
    Opt<int64> oi = variant_init Opt<int64>(Some = 55);
    Opt<float64> of = variant_init Opt<float64>(Some = 4.5);
    Opt<int64> on = variant_init Opt<int64>(None);

    int64 r1 = 0;
    match oi {
        | Some(v) => { r1 = v; }
        | None => { r1 = 0 - 1; }
    }
    when r1 != 55 { yield 1; }

    float64 r2 = 0.0;
    match of {
        | Some(fv) => { r2 = fv; }
        | None => { r2 = 0.0; }
    }
    when r2 != 4.5 { yield 2; }

    int64 r3 = 0;
    match on {
        | Some(v3) => { r3 = v3; }
        | None => { r3 = 123; }
    }
    when r3 != 123 { yield 3; }
    emit "GEN_03_OK";
    yield 0;
}
'@

# 4. Negative: arity mismatch Box<int64, float64> -> code=5
Run-Neg -Name "GEN_04_Neg_Arity" -ExpectedCompileRc 5 -Code @'
record Box<T> {
    val = T;
}
process main() -> int64 {
    Box<int64, float64> b = record_init Box<int64, float64> { val = 1 };
    yield 0;
}
'@

# 5. Negative: numeric bound violation NumBox<text> -> code=10
Run-Neg -Name "GEN_05_Neg_NumericBound" -ExpectedCompileRc 10 -Code @'
record NumBox<T: numeric> {
    val = T;
}
process main() -> int64 {
    NumBox<text> b = record_init NumBox<text> { val = "bad" };
    yield 0;
}
'@

Write-Host "`n=== M118 Phase 1 Generics Summary: $passed passed, $failed failed ==="
if ($failed -gt 0) { exit 1 }
exit 0
