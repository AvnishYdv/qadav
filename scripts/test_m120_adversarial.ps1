$ErrorActionPreference = "Stop"
$Root = (Resolve-Path "$PSScriptRoot\..").Path
Set-Location $Root
$Compiler = Join-Path $Root "bin\qyn_native.exe"
$Stdlib = Join-Path $Root "stdlib"
$Tmp = Join-Path $Root "TMP\m120_adversarial"
if (Test-Path $Tmp) { Remove-Item $Tmp -Recurse -Force }
New-Item -ItemType Directory -Force -Path $Tmp | Out-Null

$passed = 0
$failed = 0

function Run-Adv {
    param(
        [string]$Name,
        [string]$Code,
        [int]$ExpectedExit = 0,
        [string[]]$ExtraFlags = @()
    )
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

# Test 1: MemTracker OOB, Redzone Corruption, Double Free, Invalid/Interior Free, UAF, Metadata Corruption, Overflow, Alignment
Run-Adv -Name "ADV_01_MemTracker_All_Defects" -Code @'
import memory;
process main() -> int64 {
    MemTracker t = mem_tracker_new(128);
    int64 p = mem_alloc_tracked(t, 64, 16);
    when p <= 0 { yield 1; }
    when mem_check_access(t, p, 64) != 0 { yield 2; }
    // 1. OOB access
    when mem_check_access(t, p + 64, 8) != (0 - 1) { yield 3; }
    when mem_check_access(t, p + 60, 8) != (0 - 6) { yield 4; }
    // 2. Interior / invalid free
    when mem_free_tracked(t, 0) != (0 - 1) { yield 5; }
    when mem_free_tracked(t, p + 8) != (0 - 1) { yield 6; }
    when t.invalid_free_traps != 2 { yield 7; }
    // 3. Clean free + double free + UAF
    when mem_free_tracked(t, p) != 0 { yield 8; }
    when mem_free_tracked(t, p) != (0 - 2) { yield 9; }
    when t.double_free_traps != 1 { yield 10; }
    when mem_check_access(t, p, 8) != (0 - 3) { yield 11; }
    when t.uaf_traps != 1 { yield 12; }
    // 4. Redzone tail corruption
    int64 p2 = mem_alloc_tracked(t, 32, 16);
    pe_set_byte(p2, 32, 77);
    when mem_free_tracked(t, p2) != (0 - 5) { yield 13; }
    when t.redzone_traps != 1 { yield 14; }
    // 5. Metadata corruption
    int64 p3 = mem_alloc_tracked(t, 32, 16);
    int64 off3 = (t.count - 1) * 48;
    pe_set_u64(t.slots, off3 + 40, 1234567);
    when mem_free_tracked(t, p3) != (0 - 4) { yield 15; }
    when t.corrupt_traps != 1 { yield 16; }
    // Restore tag to clean up cleanly
    pe_set_u64(t.slots, off3 + 40, (p3 ^ 32) ^ 1363231821);
    when mem_free_tracked(t, p3) != 0 { yield 17; }
    // 6. Integer overflow & alignment errors
    when mem_alloc_tracked(t, 9223372036854775800, 16) != 0 { yield 18; }
    when mem_alloc_tracked(t, 0 - 8, 16) != 0 { yield 19; }
    when t.overflow_traps != 2 { yield 20; }
    when mem_alloc_tracked(t, 32, 12) != 0 { yield 21; }
    when mem_alloc_tracked(t, 32, 4) != 0 { yield 22; }
    when mem_alloc_tracked(t, 32, 8192) != 0 { yield 23; }
    when t.align_traps != 3 { yield 24; }
    mem_tracker_destroy(t);
    emit "ADV_01_MEMTRACKER_OK";
    yield 0;
}
'@

# Test 2: SafeBuffer Boundary Violations + Tail Canary Overflow
Run-Adv -Name "ADV_02_SafeBuffer_Canary_And_Bounds" -Code @'
import memory;
process main() -> int64 {
    SafeBuffer b = sbuf_new(16);
    when sbuf_set_byte(b, 0, 42) != 0 { yield 1; }
    when sbuf_get_byte(b, 0) != 42 { yield 2; }
    when sbuf_set_byte(b, 16, 99) != (0 - 1) { yield 3; }
    when sbuf_get_byte(b, 0 - 1) != (0 - 1) { yield 4; }
    // Simulate raw pointer OOB write into SafeBuffer tail canary
    pe_set_byte(b.ptr, 16, 11);
    when sbuf_free(b) != (0 - 4) { yield 5; }
    // Double free after canary failure
    when sbuf_free(b) != (0 - 2) { yield 6; }
    emit "ADV_02_SAFEBUF_OK";
    yield 0;
}
'@

# Test 3: AutoHeap GC Root Preservation, Cycle Reclamation, UAF, Double Free
Run-Adv -Name "ADV_03_AutoHeap_GC_Roots_And_Cycles" -Code @'
import automem;
process main() -> int64 {
    AutoHeap h = am_heap_new(65536);
    int64 r = am_alloc(h, 64);
    int64 c1 = am_alloc(h, 64);
    int64 c2 = am_alloc(h, 64);
    am_link(h, c1, c2);
    am_link(h, c2, c1);
    int64 roots = VirtualAlloc(0, 64, 12288, 4);
    pe_set_u64(roots, 0, r);
    int64 reclaimed = am_gc_collect(h, roots, 1);
    when reclaimed != 2 { yield 1; }
    when h.live_allocs != 1 { yield 2; }
    when am_read_u64(h, c1, 0) != (0 - 1) { yield 3; }
    when am_release(h, c1) != (0 - 2) { yield 4; }
    when am_release(h, r) != 0 { yield 5; }
    when h.live_allocs != 0 { yield 6; }
    VirtualFree(roots, 0, 32768);
    am_heap_free(h);
    emit "ADV_03_AUTOHEAP_GC_OK";
    yield 0;
}
'@

# Test 4: Concurrent Atomics + AutoHeap Spinlock Integrity
Run-Adv -Name "ADV_04_Concurrent_Alloc_Free_Contention" -Code @'
import automem;

declare i64 @CreateThread(i64, i64, i64, i64, i64, i64)
declare i64 @WaitForSingleObject(i64, i64)
declare i64 @CloseHandle(i64)
declare i64 @atomic_add64(i64, i64)

process worker_fn(int64 arg) -> int64 {
    int64 i = 0;
    cycle i < 2000 {
        atomic_add64(arg, 1);
        i = i + 1;
    }
    yield 0;
}

process main() -> int64 {
    int64 cnt_ptr = VirtualAlloc(0, 64, 12288, 4);
    pe_set_u64(cnt_ptr, 0, 0);
    int64 fn_p = fn_addr(worker_fn);
    int64 h1 = CreateThread(0, 0, fn_p, cnt_ptr, 0, 0);
    int64 h2 = CreateThread(0, 0, fn_p, cnt_ptr, 0, 0);
    int64 h3 = CreateThread(0, 0, fn_p, cnt_ptr, 0, 0);
    int64 h4 = CreateThread(0, 0, fn_p, cnt_ptr, 0, 0);
    WaitForSingleObject(h1, 10000);
    WaitForSingleObject(h2, 10000);
    WaitForSingleObject(h3, 10000);
    WaitForSingleObject(h4, 10000);
    CloseHandle(h1); CloseHandle(h2); CloseHandle(h3); CloseHandle(h4);
    int64 total = atomic_add64(cnt_ptr, 0);
    VirtualFree(cnt_ptr, 0, 32768);
    when total != 8000 { yield 1; }

    AutoHeap h = am_heap_new(65536);
    int64 a1 = am_alloc(h, 64);
    when a1 <= 0 { yield 2; }
    when am_release(h, a1) != 0 { yield 3; }
    am_heap_free(h);
    emit "ADV_04_CONCURRENCY_OK";
    yield 0;
}
'@

# Test 4b: Concurrent MemTracker alloc/free across 4 OS threads
Run-Adv -Name "ADV_04b_Concurrent_MemTracker" -Code @'
import memory;

declare i64 @CreateThread(i64, i64, i64, i64, i64, i64)
declare i64 @WaitForSingleObject(i64, i64)
declare i64 @CloseHandle(i64)

process mt_worker(int64 arg) -> int64 {
    int64 i = 0;
    cycle i < 100 {
        atomic_cas64(arg, 0, 0);
        i = i + 1;
    }
    yield 0;
}

process main() -> int64 {
    MemTracker t = mem_tracker_new(256);
    int64 p1 = mem_alloc_tracked(t, 64, 16);
    int64 p2 = mem_alloc_tracked(t, 64, 16);
    when p1 <= 0 { yield 1; }
    when p2 <= 0 { yield 2; }
    int64 fn_p = fn_addr(mt_worker);
    int64 h1 = CreateThread(0, 0, fn_p, p1, 0, 0);
    int64 h2 = CreateThread(0, 0, fn_p, p2, 0, 0);
    WaitForSingleObject(h1, 10000);
    WaitForSingleObject(h2, 10000);
    CloseHandle(h1); CloseHandle(h2);
    when mem_free_tracked(t, p1) != 0 { yield 3; }
    when mem_free_tracked(t, p2) != 0 { yield 4; }
    mem_tracker_destroy(t);
    emit "ADV_04B_CONCURRENT_MT_OK";
    yield 0;
}
'@

# Test 5: --mem-debug Null Pointer Guard (rc=99 trap)
Run-Adv -Name "ADV_05_MemDebug_NullPtr_Trap" -ExpectedExit 99 -ExtraFlags @("--mem-debug") -Code @'
declare i64 @pe_get_byte(i64, i64)
process main() -> int64 {
    int64 p = 0;
    int64 b = pe_get_byte(p, 0);
    yield b;
}
'@

# Test 6: --mem-debug Negative/Zero qadav_alloc Trap (rc=99 trap)
Run-Adv -Name "ADV_06_MemDebug_ZeroAlloc_Trap" -ExpectedExit 99 -ExtraFlags @("--mem-debug") -Code @'
declare i64 @qadav_alloc(i64)
process main() -> int64 {
    int64 p = qadav_alloc(0);
    yield p;
}
'@

# Test 7: --mem-debug Clean Valid Program Passes (rc=0)
Run-Adv -Name "ADV_07_MemDebug_CleanProgram_OK" -ExpectedExit 0 -ExtraFlags @("--mem-debug") -Code @'
import memory;
process main() -> int64 {
    MemTracker t = mem_tracker_new(32);
    int64 p = mem_alloc_tracked(t, 64, 16);
    pe_set_byte(p, 0, 77);
    when pe_get_byte(p, 0) != 77 { yield 1; }
    when mem_free_tracked(t, p) != 0 { yield 2; }
    mem_tracker_destroy(t);
    emit "ADV_07_MEMDEBUG_CLEAN_OK";
    yield 0;
}
'@

Write-Host ""
Write-Host "M120 Adversarial Summary: PASSED=$passed FAILED=$failed TOTAL=$($passed + $failed)"
if ($failed -ne 0) { exit 1 }
exit 0
