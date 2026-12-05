$ErrorActionPreference = "Stop"
$Root = (Resolve-Path "$PSScriptRoot\..").Path
Set-Location $Root
$Compiler = Join-Path $Root "bin\qyn_native.exe"
$Stdlib = Join-Path $Root "stdlib"
$Tmp = Join-Path $Root "TMP\m121_pointer_safety"
if (Test-Path $Tmp) { Remove-Item $Tmp -Recurse -Force }
New-Item -ItemType Directory -Force -Path $Tmp | Out-Null

$passed = 0
$failed = 0

function Run-M121 {
    param([string]$Name, [string]$Code, [int]$ExpectedExit = 0, [string[]]$ExtraFlags = @())
    $ydv = Join-Path $Tmp "$Name.ydv"
    $exe = Join-Path $Tmp "$Name.exe"
    [System.IO.File]::WriteAllText($ydv, $Code, [System.Text.Encoding]::UTF8)
    $ErrorActionPreference = "Continue"
    $argsList = @($ydv, "-I", $Stdlib, "--ir-backend") + $ExtraFlags + @("-o", $exe)
    $out = & $Compiler @argsList 2>&1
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
        Write-Host "[FAIL] $Name run rc=$rrc (expected $ExpectedExit) : $($run | Out-String)" -ForegroundColor Red
        $script:failed++
        return
    }
    Write-Host "[PASS] $Name (rc=$rrc) $($run | Out-String)".Trim() -ForegroundColor Green
    $script:passed++
}

# PS_01: All 18 M121-B MemTracker + ProvPtr + SafeBuffer detection cases
Run-M121 -Name "PS_01_All_18_Detection_Cases" -Code @'
import memory;
process main() -> int64 {
    MemTracker t = mem_tracker_new(64);
    ProvPtr p = mem_alloc_prov(t, 16, 16);
    when p.magic != 1347571542 { yield 1; }

    // 1-2: Valid in-bounds write & read
    when mem_ptr_set_byte(t, p, 42) != 0 { yield 2; }
    when mem_ptr_get_byte(t, p) != 42 { yield 3; }

    // 3-4: 1-byte OOB read & write
    ProvPtr oob1 = mem_ptr_offset(p, 16);
    when mem_ptr_get_byte(t, oob1) != (0 - 6) { yield 4; }
    when mem_ptr_set_byte(t, oob1, 99) != (0 - 6) { yield 5; }

    // 5: Large positive offset
    ProvPtr oob_big = mem_ptr_offset(p, 1000000);
    when mem_ptr_get_byte(t, oob_big) != (0 - 6) { yield 6; }

    // 6: Negative offset
    ProvPtr neg = mem_ptr_offset(p, 0 - 1);
    when mem_ptr_get_byte(t, neg) != (0 - 6) { yield 7; }

    // 7: Integer overflow during offset calculation
    ProvPtr ovf = mem_ptr_offset(p, 9223372036854775800);
    when mem_ptr_get_byte(t, ovf) != (0 - 1) { yield 8; }

    // 8: Interior pointer valid access & OOB u64 spanning boundary
    ProvPtr mid = mem_ptr_offset(p, 8);
    when mem_ptr_write_u64(t, mid, 777) != 0 { yield 9; }
    when mem_ptr_read_u64(t, mid) != 777 { yield 10; }
    ProvPtr span = mem_ptr_offset(p, 12);
    when mem_ptr_read_u64(t, span) != (0 - 6) { yield 11; }

    // 9-12: Interior free rejected (-1), valid free (0), double free (-2), access after free (-3), invalid free (-1)
    when mem_ptr_free(t, mid) != (0 - 1) { yield 12; }
    when mem_ptr_free(t, p) != 0 { yield 13; }
    when mem_ptr_free(t, p) != (0 - 2) { yield 14; }
    when mem_ptr_get_byte(t, p) != (0 - 3) { yield 15; }
    when mem_free_tracked(t, 123456) != (0 - 1) { yield 16; }

    // 13: Stale pointer after slot reuse (max_slots=64: fill 64 slots, free slot 0, realloc slot 0 -> gen mismatch -7)
    MemTracker tr = mem_tracker_new(64);
    ProvPtr first = mem_alloc_prov(tr, 16, 16);
    int64 i = 1;
    cycle i < 64 {
        mem_alloc_tracked(tr, 16, 16);
        i = i + 1;
    }
    when mem_ptr_free(tr, first) != 0 { yield 17; }
    ProvPtr reused = mem_alloc_prov(tr, 16, 16);
    when reused.slot_idx != 0 { yield 18; }
    when mem_ptr_get_byte(tr, first) != (0 - 7) { yield 19; }
    when mem_ptr_free(tr, first) != (0 - 7) { yield 20; }
    mem_tracker_destroy(tr);

    // 14: Redzone corruption (-5)
    int64 rz = mem_alloc_tracked(t, 16, 16);
    pe_set_byte(rz, 16, 88);
    when mem_free_tracked(t, rz) != (0 - 5) { yield 21; }

    // 15: Metadata corruption (-4)
    int64 mc = mem_alloc_tracked(t, 16, 16);
    int64 moff = (t.count - 1) * 48;
    pe_set_u64(t.slots, moff + 40, 999);
    when mem_free_tracked(t, mc) != (0 - 4) { yield 22; }
    pe_set_u64(t.slots, moff + 40, (mc ^ 16) ^ 1363231821);
    when mem_free_tracked(t, mc) != 0 { yield 23; }

    // 16-18: Zero-size alloc, overflow alloc, alignment violations
    when mem_alloc_tracked(t, 0, 16) != 0 { yield 24; }
    when mem_alloc_tracked(t, 9223372036854775800, 16) != 0 { yield 25; }
    when mem_alloc_tracked(t, 16, 12) != 0 { yield 26; }
    when mem_alloc_tracked(t, 16, 4) != 0 { yield 27; }

    mem_tracker_destroy(t);
    emit "PS_01_ALL_18_OK";
    yield 0;
}
'@

# PS_02: --mem-debug negative offset trap (rc=99)
Run-M121 -Name "PS_02_MemDebug_NegOffset_Trap" -ExpectedExit 99 -ExtraFlags @("--mem-debug") -Code @'
declare i64 @VirtualAlloc(i64, i64, i64, i64)
declare i64 @pe_get_byte(i64, i64)
process main() -> int64 {
    int64 p = VirtualAlloc(0, 64, 12288, 4);
    int64 b = pe_get_byte(p, 0 - 1);
    yield b;
}
'@

# PS_03: --mem-debug ptr + off signed overflow trap (rc=99)
Run-M121 -Name "PS_03_MemDebug_PtrOverflow_Trap" -ExpectedExit 99 -ExtraFlags @("--mem-debug") -Code @'
declare i64 @VirtualAlloc(i64, i64, i64, i64)
declare i64 @pe_get_byte(i64, i64)
process main() -> int64 {
    int64 p = VirtualAlloc(0, 64, 12288, 4);
    int64 b = pe_get_byte(p, 9223372036854775800);
    yield b;
}
'@

# PS_04: --mem-debug null pointer store trap (rc=99)
Run-M121 -Name "PS_04_MemDebug_NullStore_Trap" -ExpectedExit 99 -ExtraFlags @("--mem-debug") -Code @'
declare void @pe_set_u64(i64, i64, i64)
process main() -> int64 {
    pe_set_u64(0, 0, 123);
    yield 0;
}
'@

Write-Host ""
Write-Host "M121 Pointer Safety Summary: PASSED=$passed FAILED=$failed TOTAL=$($passed + $failed)"
if ($failed -ne 0) { exit 1 }
exit 0
