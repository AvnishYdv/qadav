# scripts/test_m91_tensor_matmul.ps1
# M91 Phase O & L: Native tensor<float64>[R, C] + stub_matmul Correctness & Comparative Benchmark
$ErrorActionPreference = "Continue"
$enc = New-Object System.Text.UTF8Encoding($false)
$comp = ".\bin\qyn_native.exe"
$passed = 0; $failed = 0

function Assert-Eq($name, $actual, $expected) {
    if ($actual -eq $expected) { Write-Host "  [PASS] $name ($actual)"; $script:passed++ }
    else { Write-Host "  [FAIL] $name : got $actual, expected $expected"; $script:failed++ }
}

Write-Host "=== M91 TENSOR MATMUL & PCC FIELD-2/3 SUITE ==="

# 1. Correctness: 2x2 [[1,2],[3,4]] * [[5,6],[7,8]] = [[19,22],[43,50]] + corrupt_pcc field 2 & 3
$src1 = @"
declare i64 @pe_get_byte(i64, i64)
process main() -> int64 {
    tensor<float64>[2, 2] a = tensor[[1.0, 2.0], [3.0, 4.0]] .
    tensor<float64>[2, 2] b = tensor[[5.0, 6.0], [7.0, 8.0]] .
    @gpu gpu_matmul a, b into c .
    int64 r = pe_get_byte(c, 0) .
    int64 cl = pe_get_byte(c, 8) .
    // Check C[0,0]==19.0 (0x4033000000000000 -> byte+7=0x40=64, byte+6=0x33=51) and C[1,1]==50.0 (0x4049000000000000 -> byte+7=64, byte+6=0x49=73)
    int64 c00_b6 = pe_get_byte(c, 24 + 6) .
    int64 c00_b7 = pe_get_byte(c, 24 + 7) .
    int64 c11_b6 = pe_get_byte(c, 24 + 24 + 6) .
    int64 c11_b7 = pe_get_byte(c, 24 + 24 + 7) .

    pcc_attest ast = "a1" codegen = "c1" ir = "i1" into cert2 .
    corrupt_pcc cert2 field = 2 .
    pcc_verify cert2 into v2 .

    pcc_attest ast = "a1" codegen = "c1" ir = "i1" into cert3 .
    corrupt_pcc cert3 field = 3 .
    pcc_verify cert3 into v3 .

    emit "MATMUL 2x2 r=" . emit r . emit " c=" . emit cl .
         emit " c00_6=" . emit c00_b6 . emit " c11_6=" . emit c11_b6 .
         emit " pcc_v2=" . emit v2 . emit " pcc_v3=" . emit v3 . emit "\n" .

    when r == 2 && cl == 2 && c00_b6 == 51 && c00_b7 == 64 && c11_b6 == 73 && c11_b7 == 64 && v2 == 0 && v3 == 0 {
        yield 0 .
    }
    yield 1 .
}
"@
$f1 = "$env:TEMP\m91_ten_ok.ydv"; $e1 = "$env:TEMP\m91_ten_ok.exe"
[IO.File]::WriteAllText($f1, $src1, $enc)
& $comp $f1 -o $e1 | Out-Null
Assert-Eq "TensorMatmul_Compile" $LASTEXITCODE 0
if ($LASTEXITCODE -eq 0) {
    $out1 = & $e1
    Write-Host "  OUT: $out1"
    Assert-Eq "TensorMatmul_And_PCC_F23" $LASTEXITCODE 0
}

# 2. Comparative Benchmark: 100,000x 2x2 Matmul Native stub_matmul vs Scalar array<float64> loop
$benchNat = @"
declare i64 @GetTickCount64()
process main() -> int64 {
    tensor<float64>[2, 2] a = tensor[[1.0, 2.0], [3.0, 4.0]] .
    tensor<float64>[2, 2] b = tensor[[5.0, 6.0], [7.0, 8.0]] .
    int64 t0 = GetTickCount64() .
    int64 it = 0 .
    cycle it < 100000 {
        @gpu gpu_matmul a, b into c .
        it = it + 1 .
    }
    int64 t1 = GetTickCount64() .
    emit "NAT_MS=" . emit (t1 - t0) . emit "\n" .
    yield 0 .
}
"@
$benchSca = @"
declare i64 @GetTickCount64()
process main() -> int64 {
    array<float64> a = [1.0, 2.0, 3.0, 4.0] .
    array<float64> b = [5.0, 6.0, 7.0, 8.0] .
    array<float64> c = [0.0, 0.0, 0.0, 0.0] .
    int64 t0 = GetTickCount64() .
    int64 it = 0 .
    cycle it < 100000 {
        int64 i = 0 .
        cycle i < 2 {
            int64 j = 0 .
            cycle j < 2 {
                float64 acc = 0.0 .
                int64 k = 0 .
                cycle k < 2 {
                    acc = acc + a[i * 2 + k] * b[k * 2 + j] .
                    k = k + 1 .
                }
                c[i * 2 + j] = acc .
                j = j + 1 .
            }
            i = i + 1 .
        }
        it = it + 1 .
    }
    int64 t1 = GetTickCount64() .
    emit "SCA_MS=" . emit (t1 - t0) . emit "\n" .
    yield 0 .
}
"@
$fn = "$env:TEMP\m91_bn.ydv"; $en = "$env:TEMP\m91_bn.exe"
$fs = "$env:TEMP\m91_bs.ydv"; $es = "$env:TEMP\m91_bs.exe"
[IO.File]::WriteAllText($fn, $benchNat, $enc)
[IO.File]::WriteAllText($fs, $benchSca, $enc)
& $comp $fn -o $en | Out-Null; Assert-Eq "BenchNat_Compile" $LASTEXITCODE 0
& $comp $fs -o $es | Out-Null; Assert-Eq "BenchSca_Compile" $LASTEXITCODE 0
if (Test-Path $en) { & $en | Out-Null }
if (Test-Path $es) { & $es | Out-Null }
$natMs = @(); $scaMs = @()
for ($r = 0; $r -lt 5; $r++) {
    $on = (& $en | Out-String).Trim(); if ($on -match "NAT_MS=(\d+)") { $natMs += [int]$matches[1] }
    $os = (& $es | Out-String).Trim(); if ($os -match "SCA_MS=(\d+)") { $scaMs += [int]$matches[1] }
}
$natS = $natMs | Sort-Object; $scaS = $scaMs | Sort-Object
Write-Host "  BENCH 100k 2x2: Native stub_matmul med=$($natS[2])ms ($($natMs -join ',')) | Scalar loop med=$($scaS[2])ms ($($scaMs -join ','))"

Remove-Item $f1, $e1, $fn, $en, $fs, $es -ErrorAction SilentlyContinue
Write-Host "=== M91 TENSOR MATMUL SUMMARY: $passed PASSED, $failed FAILED ==="
if ($failed -gt 0) { exit 1 }
exit 0
