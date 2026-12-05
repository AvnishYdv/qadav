$ErrorActionPreference = "Stop"
$Root = (Resolve-Path "$PSScriptRoot\..").Path
Set-Location $Root
$Compiler = Join-Path $Root "bin\qyn_native.exe"
$Stdlib = Join-Path $Root "stdlib"
$Tmp = Join-Path $Root "TMP\m122_patents"
if (Test-Path $Tmp) { Remove-Item $Tmp -Recurse -Force }
New-Item -ItemType Directory -Force -Path $Tmp | Out-Null

$passed = 0
$failed = 0

function Run-Test {
    param([string]$Name, [string]$Code)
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
    if ($rrc -ne 0) {
        Write-Host "[FAIL] $Name run rc=$rrc : $($run | Out-String)" -ForegroundColor Red
        $script:failed++
        return
    }
    Write-Host "[PASS] $Name (rc=$rrc) $($run | Out-String)".Trim() -ForegroundColor Green
    $script:passed++
}

# 1. All 10 Patent Extensions (#7, #10, #12, #13, #16, #18, #19, #20, #21, #22)
Run-Test -Name "PAT_EXT_10_Verified" -Code @'
import patents_ext;
process main() -> int64 {
    // #7 QEMWV
    array<float64> w = [1.0, 2.0, 3.0, 4.0];
    int64 seal = qemwv_seal_weights(w, 4, 98765);
    when qemwv_verify_weights(w, 4, 98765, seal) != 1 { yield 1; }
    w[0] = 99.0;
    when qemwv_verify_weights(w, 4, 98765, seal) != 0 { yield 2; }
    w[0] = 1.0;

    // #10 QECMT
    array<float64> dst = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0];
    when qecmt_project_transfer(w, 4, dst, 6) != 0 { yield 3; }
    when dst[3] < 3.99 { yield 4; }

    // #12 QECMA
    array<float64> mb = [2.0, 4.0, 6.0, 8.0];
    when qecma_attest_cross_modal(w, mb, 4, 0.99) != 1 { yield 5; }
    array<float64> orth = [0.0 - 2.0, 1.0, 0.0, 0.0];
    when qecma_attest_cross_modal(w, orth, 4, 0.90) != 0 { yield 6; }

    // #13 QEC-QEMP (single-bit flip recovery across 3 redundant copies)
    int64 orig = 123456789;
    int64 corrupted = orig ^ 16;
    when qec_qemp_recover_word(orig, corrupted, orig) != orig { yield 7; }

    // #16 QESI
    int64 cap = qesi_mint_cap(7, 3, 55555);
    when qesi_check_cap(7, 3, 55555, cap, 2) != 1 { yield 8; }
    when qesi_check_cap(7, 3, 55555, cap, 4) != 0 { yield 9; }

    // #18 CDAGA
    array<float64> g1 = [1.0, 2.0];
    array<float64> g2 = [3.0, 4.0];
    array<float64> gout = [0.0, 0.0];
    int64 a1 = qemwv_seal_weights(g1, 2, 4242);
    int64 a2 = qemwv_seal_weights(g2, 2, 4242);
    when cdaga_aggregate_attested(g1, a1, g2, a2, gout, 2, 4242) != 0 { yield 10; }
    when gout[0] < 1.99 { yield 11; }
    when cdaga_aggregate_attested(g1, a1 + 1, g2, a2, gout, 2, 4242) != (0 - 2) { yield 12; }

    // #19 BARAT (Byzantine poisoned worker g3 = [9999.0, -9999.0] rejected by median3)
    array<float64> bg1 = [1.0, 2.0];
    array<float64> bg2 = [1.2, 2.2];
    array<float64> bg3 = [9999.0, 0.0 - 9999.0];
    array<float64> bout = [0.0, 0.0];
    when barat_median3(bg1, bg2, bg3, bout, 2) != 0 { yield 13; }
    when bout[0] > 1.5 { yield 14; }

    // #20 SEA & #21 EEA
    array<float64> delta = [0.5, 0.0 - 0.5];
    when sea_attest_evolution(delta, 2, 1.0, 777) == 0 { yield 15; }
    array<float64> big_d = [5.0, 0.0 - 5.0];
    when sea_attest_evolution(big_d, 2, 1.0, 777) != 0 { yield 16; }
    when eea_clamp_envelope(big_d, 2, 0.5) != 2 { yield 17; }
    when sea_attest_evolution(big_d, 2, 1.0, 777) == 0 { yield 18; }

    // #22 AAD
    array<float64> logits = [1.0, 5.5, 2.0];
    when aad_adaptive_decode(logits, 3, 2.0) != 1 { yield 19; }
    array<float64> ambig = [3.0, 3.1, 1.0];
    when aad_adaptive_decode(ambig, 3, 1.0) != (0 - 1) { yield 20; }

    emit "PATENTS_EXT_10_OK";
    yield 0;
}
'@

# 2. Zero-alloc ProvPtr fast checked access + Result<T, E>
Run-Test -Name "FAST_PROV_AND_RESULT_OK" -Code @'
import memory;
import result;
process main() -> int64 {
    Result<int64, int64> r = variant_init Result<int64, int64>(Ok = 42);
    when res_unwrap_or<int64, int64>(r, 0) != 42 { yield 1; }

    MemTracker t = mem_tracker_new(32);
    ProvPtr p = mem_alloc_prov(t, 64, 16);
    when mem_set_byte_at(t, p, 10, 77) != 0 { yield 2; }
    when mem_get_byte_at(t, p, 10) != 77 { yield 3; }
    when mem_write_u64_at(t, p, 16, 999999) != 0 { yield 4; }
    when mem_read_u64_at(t, p, 16) != 999999 { yield 5; }
    when mem_get_byte_at(t, p, 64) != (0 - 6) { yield 6; }
    when mem_write_u64_at(t, p, 60, 1) != (0 - 6) { yield 7; }
    when mem_ptr_free(t, p) != 0 { yield 8; }
    when mem_get_byte_at(t, p, 0) != (0 - 3) { yield 9; }
    mem_tracker_destroy(t);
    emit "FAST_PROV_AND_RESULT_OK";
    yield 0;
}
'@

Write-Host ""
Write-Host "M122 Patents & FastProv Summary: PASSED=$passed FAILED=$failed"
if ($failed -ne 0) { exit 1 }
exit 0
