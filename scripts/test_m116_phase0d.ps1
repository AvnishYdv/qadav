$ErrorActionPreference = "Stop"
$Root = (Get-Item $PSScriptRoot).Parent.FullName
$Compiler = Join-Path $Root "bin\qyn_native.exe"
$StdlibDir = Join-Path $Root "stdlib"
$TmpDir = Join-Path $Root "tmp_m116_phase0d"
New-Item -ItemType Directory -Force -Path $TmpDir | Out-Null

$passed = 0
$failed = 0

Write-Host "=== M116 Phase 0D Runtime, Memory Safety & Concurrency QA ==="
Write-Host "Compiler: $Compiler (SHA256=$((Get-FileHash $Compiler -Algorithm SHA256).Hash))"

function Invoke-RuntimeCase {
    param(
        [string]$Name,
        [string]$Code,
        [int]$ExpectedExit = 0
    )
    $src = Join-Path $TmpDir "$Name.ydv"
    $exe = Join-Path $TmpDir "$Name.exe"
    [System.IO.File]::WriteAllText($src, $Code, [System.Text.Encoding]::UTF8)

    $prev = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    $cOut = (& $Compiler $src -I $StdlibDir --ir-backend -o $exe 2>&1 | Out-String).Trim()
    $cRc = $LASTEXITCODE
    $ErrorActionPreference = $prev

    if ($cRc -ne 0) {
        Write-Host "[FAIL] $Name : COMPILE rc=$cRc out=$cOut" -ForegroundColor Red
        $script:failed++
        Remove-Item $src, $exe, "$exe.obj" -Force -ErrorAction SilentlyContinue
        return
    }

    $psi = [System.Diagnostics.ProcessStartInfo]::new($exe)
    $psi.WorkingDirectory = $TmpDir
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.UseShellExecute = $false
    $p = [System.Diagnostics.Process]::Start($psi)
    $stdout = $p.StandardOutput.ReadToEnd().Trim()
    $stderr = $p.StandardError.ReadToEnd().Trim()
    $exited = $p.WaitForExit(15000)
    if (-not $exited) {
        try { $p.Kill() } catch {}
        Write-Host "[FAIL] $Name : TIMEOUT (>15s)" -ForegroundColor Red
        $script:failed++
        Remove-Item $src, $exe, "$exe.obj" -Force -ErrorAction SilentlyContinue
        return
    }
    $rc = $p.ExitCode
    Remove-Item $src, $exe, "$exe.obj" -Force -ErrorAction SilentlyContinue

    if ($rc -ne $ExpectedExit) {
        Write-Host "[FAIL] $Name : RUN rc=$rc (expected $ExpectedExit) out='$stdout' err='$stderr'" -ForegroundColor Red
        $script:failed++
        return
    }
    Write-Host "[PASS] $Name (rc=$rc) $stdout" -ForegroundColor Green
    $script:passed++
}

# 1. Allocator & Arena (stdlib/memory.ydv + stdlib/memory_ai.ydv)
Invoke-RuntimeCase -Name "P0D_01_Allocator_Arena_Alignment_Overflow_Failure" -ExpectedExit 0 -Code @'
import memory;
import memory_ai;

process main() -> int64 {
    int64 imax = 9223372036854775807;
    when mem_align16(1) != 16 { yield 1; }
    when mem_align16(17) != 32 { yield 2; }
    when mem_align16(0) != (0 - 1) { yield 3; }
    when mem_align16(0 - 5) != (0 - 1) { yield 4; }
    when mem_align16(imax) != (0 - 1) { yield 5; }
    when mem_align16(imax - 10) != (0 - 1) { yield 6; }

    when mem_plan_arena_bytes(2000000000, 2000000000) != (0 - 1) { yield 7; }
    when mem_plan_arena_bytes(0, 10) != (0 - 1) { yield 8; }

    ArenaPlan ap_bad = mem_arena_new(0);
    when ap_bad.alloc_cnt != (0 - 1) { yield 9; }
    when mem_arena_free(ap_bad) != (0 - 1) { yield 10; }

    ArenaPlan ap = mem_arena_new(256);
    when ap.base_ptr == 0 { yield 11; }
    array<float64> a1 = mem_arena_alloc_f64(ap, 8);
    when arr_len(a1) != 8 { yield 12; }
    array<float64> a_oom = mem_arena_alloc_f64(ap, 1000);
    when ap.alloc_cnt != 1 { yield 13; }
    when mem_arena_free(ap) != 0 { yield 14; }
    when mem_arena_free(ap) != (0 - 1) { yield 15; }

    QRegion r_ov = region_new(imax);
    when r_ov.is_freed != (0 - 1) { yield 16; }
    QRegion r_z = region_new(0);
    when r_z.is_freed != (0 - 1) { yield 17; }
    when region_reset(r_z) != (0 - 1) { yield 18; }

    QRegion r = region_new(128);
    when r.is_freed != 0 { yield 19; }
    int64 p1 = region_alloc(r, 1);
    int64 p2 = region_alloc(r, 17);
    when p1 == 0 || p2 == 0 { yield 20; }
    when (p2 - p1) != 16 { yield 21; }
    when region_alloc(r, imax) != 0 { yield 22; }
    when region_live_bytes(r) != 48 { yield 23; }
    when region_reset(r) != 0 { yield 24; }
    when region_live_bytes(r) != 0 { yield 25; }
    when region_destroy(r) != 0 { yield 26; }
    when region_destroy(r) != (0 - 2) { yield 27; }
    when region_reset(r) != (0 - 1) { yield 28; }
    when region_alloc(r, 16) != 0 { yield 29; }

    emit "P0D_01_OK";
    yield 0;
}
'@

# 2. SafeBuffer UAF, Double-Free, OOB, Transfer Ownership (stdlib/memory.ydv)
Invoke-RuntimeCase -Name "P0D_02_SafeBuffer_UAF_DoubleFree_OOB_Transfer" -ExpectedExit 0 -Code @'
import memory;

process main() -> int64 {
    SafeBuffer bad = sbuf_new(0);
    when bad.freed != (0 - 1) { yield 1; }
    when sbuf_free(bad) != (0 - 1) { yield 2; }

    SafeBuffer b = sbuf_new(32);
    when b.freed != 0 { yield 3; }
    when sbuf_set_byte(b, 0, 65) != 0 { yield 4; }
    when sbuf_set_byte(b, 31, 90) != 0 { yield 5; }
    when sbuf_get_byte(b, 0) != 65 { yield 6; }
    when sbuf_get_byte(b, 31) != 90 { yield 7; }
    when sbuf_get_byte(b, 0 - 1) != (0 - 1) { yield 8; }
    when sbuf_get_byte(b, 32) != (0 - 1) { yield 9; }
    when sbuf_set_byte(b, 32, 1) != (0 - 1) { yield 10; }

    SafeBuffer b2 = sbuf_transfer(b);
    when b.freed != 2 || b2.freed != 0 { yield 11; }
    when sbuf_get_byte(b, 0) != (0 - 1) { yield 12; }
    when sbuf_set_byte(b, 0, 1) != (0 - 1) { yield 13; }
    when sbuf_free(b) != (0 - 2) { yield 14; }
    when sbuf_get_byte(b2, 31) != 90 { yield 15; }
    when sbuf_free(b2) != 0 { yield 16; }
    when sbuf_free(b2) != (0 - 2) { yield 17; }
    when sbuf_get_byte(b2, 0) != (0 - 1) { yield 18; }

    when mem_free_bytes(0) != (0 - 1) { yield 19; }
    when mem_free_bytes(0 - 4) != (0 - 1) { yield 20; }

    emit "P0D_02_OK";
    yield 0;
}
'@

# 3. GC & Object Lifetime + Seeded Randomized Stress (stdlib/automem.ydv)
Invoke-RuntimeCase -Name "P0D_03_AutoHeap_GC_Cycles_Roots_Overflow_SeededStress" -ExpectedExit 0 -Code @'
import automem;

process main() -> int64 {
    int64 imax = 9223372036854775807;
    AutoHeap h = am_heap_new(4096);
    when h.slot_table == 0 || h.edge_table == 0 { yield 1; }

    // Overflow & OOB checks (am_alloc returns 0 on OOM/invalid size)
    when am_alloc(h, imax) != 0 { yield 2; }
    when am_alloc(h, 0) != 0 { yield 3; }

    int64 r0 = am_alloc(h, 32);
    int64 n1 = am_alloc(h, 32);
    int64 n2 = am_alloc(h, 32);
    int64 n3 = am_alloc(h, 32);
    when r0 <= 0 || n1 <= 0 || n2 <= 0 || n3 <= 0 { yield 4; }

    when am_write_u64(h, r0, 0, 777) != 0 { yield 5; }
    when am_read_u64(h, r0, 0) != 777 { yield 6; }
    when am_write_u64(h, r0, imax - 2, 1) != (0 - 3) { yield 7; }
    when am_read_u64(h, r0, 28) != (0 - 3) { yield 8; }

    // Reachable r0 -> n1, unreachable 2-node cycle n2 <-> n3
    when am_link(h, r0, n1) != 0 { yield 9; }
    when am_link(h, n2, n3) != 0 { yield 10; }
    when am_link(h, n3, n2) != 0 { yield 11; }

    int64 roots = VirtualAlloc(0, 64, 12288, 4);
    pe_set_u64(roots, 0, r0);
    pe_set_u64(roots, 8, 999999); // invalid root handle ignored safely
    int64 freed_gc = am_gc_collect(h, roots, 2);
    VirtualFree(roots, 0, 32768);
    when freed_gc != 2 { yield 12; }
    when am_read_u64(h, r0, 0) != 777 { yield 13; }
    when am_read_u64(h, n2, 0) != (0 - 1) { yield 14; } // UAF on collected cycle
    when am_release(h, n2) != (0 - 2) { yield 15; }   // double-free trap

    // Deterministic seeded randomized stress (seed=116042)
    int64 seed = 116042;
    int64 handles = VirtualAlloc(0, 512, 12288, 4);
    int64 i = 0;
    cycle i < 64 {
        seed = (seed * 1103515245 + 12345) % 2147483647;
        int64 hh = am_alloc(h, 16);
        when hh > 0 {
            pe_set_u64(handles, i * 8, hh);
            am_write_u64(h, hh, 0, i + 100);
            when (seed % 3) == 0 && i > 0 {
                int64 prev = _am_get_u64(handles, (i - 1) * 8);
                when prev > 0 { am_link(h, prev, hh); }
            }
            when (seed % 2) == 0 { am_release(h, hh); }
        }
        i = i + 1;
    }
    int64 empty_roots = VirtualAlloc(0, 16, 12288, 4);
    am_gc_collect(h, empty_roots, 0);
    VirtualFree(empty_roots, 0, 32768);
    VirtualFree(handles, 0, 32768);
    when h.live_bytes != 0 { yield 16; }
    when am_heap_free(h) != 0 { yield 17; }

    emit "P0D_03_OK seed=116042 live=0";
    yield 0;
}
'@

# 4a. Threads & Atomics Contention (4 workers, atomic_add64 + atomic_cas64)
Invoke-RuntimeCase -Name "P0D_04a_Threads_Atomics_Contention" -ExpectedExit 0 -Code @'
declare i64 @VirtualAlloc(i64, i64, i64, i64)
declare i64 @VirtualFree(i64, i64, i64)
declare i64 @CreateThread(i64, i64, i64, i64, i64, i64)
declare i64 @WaitForSingleObject(i64, i64)
declare i64 @GetExitCodeThread(i64, i64)
declare i64 @CloseHandle(i64)
declare i64 @atomic_add64(i64, i64)
declare i64 @atomic_cas64(i64, i64, i64)
declare void @pe_set_u64(i64, i64, i64)
declare i64 @pe_get_byte(i64, i64)

process worker_add(int64 ctx_ptr) -> int64 {
    int64 cnt_ptr = atomic_add64(ctx_ptr, 0);
    int64 cas_ptr = atomic_add64(ctx_ptr + 8, 0);
    int64 i = 0;
    cycle i < 5000 {
        atomic_add64(cnt_ptr, 1);
        int64 done = 0;
        cycle done == 0 {
            int64 cur = atomic_add64(cas_ptr, 0);
            when atomic_cas64(cas_ptr, cur, cur + 1) == cur { done = 1; }
        }
        i = i + 1;
    }
    yield 42;
}

process main() -> int64 {
    int64 shared = VirtualAlloc(0, 64, 12288, 4);
    int64 cnt_ptr = shared;
    int64 cas_ptr = shared + 8;
    int64 ctx = shared + 16;
    pe_set_u64(ctx, 0, cnt_ptr);
    pe_set_u64(ctx, 8, cas_ptr);

    int64 threads = VirtualAlloc(0, 64, 12288, 4);
    int64 tid_buf = VirtualAlloc(0, 16, 12288, 4);
    int64 t = 0;
    cycle t < 4 {
        int64 h = CreateThread(0, 0, fn_addr(worker_add), ctx, 0, tid_buf);
        when h == 0 { yield 1; }
        pe_set_u64(threads, t * 8, h);
        t = t + 1;
    }

    int64 code_buf = VirtualAlloc(0, 16, 12288, 4);
    t = 0;
    cycle t < 4 {
        int64 h2 = atomic_add64(threads + (t * 8), 0);
        int64 wr = WaitForSingleObject(h2, 10000);
        when wr != 0 { yield 2; }
        GetExitCodeThread(h2, code_buf);
        when pe_get_byte(code_buf, 0) != 42 { yield 3; }
        CloseHandle(h2);
        t = t + 1;
    }

    int64 tot_add = atomic_add64(cnt_ptr, 0);
    int64 tot_cas = atomic_add64(cas_ptr, 0);
    when tot_add != 20000 || tot_cas != 20000 { yield 4; }

    VirtualFree(tid_buf, 0, 32768);
    VirtualFree(code_buf, 0, 32768);
    VirtualFree(threads, 0, 32768);
    VirtualFree(shared, 0, 32768);
    emit "P0D_04a_OK add=20000 cas=20000";
    yield 0;
}
'@

# 4b. Bounded Timeout Handling (WAIT_TIMEOUT == 258)
Invoke-RuntimeCase -Name "P0D_04b_Bounded_Timeout_Handling" -ExpectedExit 0 -Code @'
declare i64 @VirtualAlloc(i64, i64, i64, i64)
declare i64 @VirtualFree(i64, i64, i64)
declare i64 @CreateThread(i64, i64, i64, i64, i64, i64)
declare i64 @WaitForSingleObject(i64, i64)
declare i64 @CloseHandle(i64)
declare i64 @Sleep(i64)

process slow_worker(int64 arg) -> int64 {
    Sleep(100);
    yield 9;
}

process main() -> int64 {
    int64 tid_buf = VirtualAlloc(0, 16, 12288, 4);
    int64 hs = CreateThread(0, 0, fn_addr(slow_worker), 0, 0, tid_buf);
    when hs == 0 { yield 5; }
    int64 w_to = WaitForSingleObject(hs, 10);
    when w_to != 258 { yield 6; }
    WaitForSingleObject(hs, 5000);
    CloseHandle(hs);
    VirtualFree(tid_buf, 0, 32768);
    emit "P0D_04b_OK timeout=258";
    yield 0;
}
'@

# 4c. Combined Multi-Worker CreateThread (2 distinct worker functions + timeout + exit codes)
Invoke-RuntimeCase -Name "P0D_04c_DualWorker_CreateThread_Combined" -ExpectedExit 0 -Code @'
declare i64 @VirtualAlloc(i64, i64, i64, i64)
declare i64 @VirtualFree(i64, i64, i64)
declare i64 @CreateThread(i64, i64, i64, i64, i64, i64)
declare i64 @WaitForSingleObject(i64, i64)
declare i64 @GetExitCodeThread(i64, i64)
declare i64 @CloseHandle(i64)
declare i64 @Sleep(i64)
declare i64 @atomic_add64(i64, i64)
declare i64 @atomic_cas64(i64, i64, i64)
declare void @pe_set_u64(i64, i64, i64)
declare i64 @pe_get_byte(i64, i64)

process worker_add(int64 ctx_ptr) -> int64 {
    int64 cnt_ptr = atomic_add64(ctx_ptr, 0);
    int64 cas_ptr = atomic_add64(ctx_ptr + 8, 0);
    int64 i = 0;
    cycle i < 2500 {
        atomic_add64(cnt_ptr, 1);
        int64 done = 0;
        cycle done == 0 {
            int64 cur = atomic_add64(cas_ptr, 0);
            when atomic_cas64(cas_ptr, cur, cur + 1) == cur { done = 1; }
        }
        i = i + 1;
    }
    yield 42;
}

process slow_worker(int64 arg) -> int64 {
    Sleep(100);
    yield 9;
}

process main() -> int64 {
    int64 shared = VirtualAlloc(0, 64, 12288, 4);
    int64 cnt_ptr = shared;
    int64 cas_ptr = shared + 8;
    int64 ctx = shared + 16;
    pe_set_u64(ctx, 0, cnt_ptr);
    pe_set_u64(ctx, 8, cas_ptr);

    int64 tid_buf = VirtualAlloc(0, 16, 12288, 4);
    int64 code_buf = VirtualAlloc(0, 16, 12288, 4);
    int64 h1 = CreateThread(0, 0, fn_addr(worker_add), ctx, 0, tid_buf);
    int64 h2 = CreateThread(0, 0, fn_addr(worker_add), ctx, 0, tid_buf);
    int64 hs = CreateThread(0, 0, fn_addr(slow_worker), 0, 0, tid_buf);
    when h1 == 0 || h2 == 0 || hs == 0 { yield 1; }

    when WaitForSingleObject(hs, 10) != 258 { yield 2; }
    when WaitForSingleObject(h1, 10000) != 0 { yield 3; }
    when WaitForSingleObject(h2, 10000) != 0 { yield 4; }
    when WaitForSingleObject(hs, 5000) != 0 { yield 5; }

    GetExitCodeThread(h1, code_buf);
    when pe_get_byte(code_buf, 0) != 42 { yield 6; }
    GetExitCodeThread(h2, code_buf);
    when pe_get_byte(code_buf, 0) != 42 { yield 7; }
    GetExitCodeThread(hs, code_buf);
    when pe_get_byte(code_buf, 0) != 9 { yield 8; }

    CloseHandle(h1);
    CloseHandle(h2);
    CloseHandle(hs);

    when atomic_add64(cnt_ptr, 0) != 5000 || atomic_add64(cas_ptr, 0) != 5000 { yield 9; }

    VirtualFree(code_buf, 0, 32768);
    VirtualFree(tid_buf, 0, 32768);
    VirtualFree(shared, 0, 32768);
    emit "P0D_04c_OK dual_workers=5000 timeout=258";
    yield 0;
}
'@

# 5. Direct stdlib/concurrency.ydv test (expects exit 1 per concurrency.ydv main)
Invoke-RuntimeCase -Name "P0D_05_Stdlib_Concurrency_Direct" -ExpectedExit 1 -Code (Get-Content (Join-Path $StdlibDir "concurrency.ydv") -Raw -Encoding UTF8)

Remove-Item $TmpDir -Recurse -Force -ErrorAction SilentlyContinue
Write-Host "`n=== M116 Phase 0D Summary: $passed passed, $failed failed ==="
if ($failed -gt 0) { exit 1 }
exit 0
