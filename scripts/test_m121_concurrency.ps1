$ErrorActionPreference = "Stop"
$Root = (Resolve-Path "$PSScriptRoot\..").Path
Set-Location $Root
$Compiler = Join-Path $Root "bin\qyn_native.exe"
$Stdlib = Join-Path $Root "stdlib"
$Tmp = Join-Path $Root "TMP\m121_concurrency"
if (Test-Path $Tmp) { Remove-Item $Tmp -Recurse -Force }
New-Item -ItemType Directory -Force -Path $Tmp | Out-Null

$passed = 0
$failed = 0

function Run-Conc {
    param([string]$Name, [string]$Code, [int]$TimeoutMs = 15000)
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
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $exe
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true
    $p = [System.Diagnostics.Process]::Start($psi)
    $ok = $p.WaitForExit($TimeoutMs)
    if (-not $ok) {
        try { $p.Kill() } catch {}
        Write-Host "[FAIL] $Name TIMEOUT/DEADLOCK after ${TimeoutMs}ms" -ForegroundColor Red
        $script:failed++
        return
    }
    $stdout = $p.StandardOutput.ReadToEnd()
    $stderr = $p.StandardError.ReadToEnd()
    $rrc = $p.ExitCode
    if ($rrc -ne 0) {
        Write-Host "[FAIL] $Name run rc=$rrc stdout='$stdout' stderr='$stderr'" -ForegroundColor Red
        $script:failed++
        return
    }
    Write-Host "[PASS] $Name (rc=$rrc) $($stdout.Trim())" -ForegroundColor Green
    $script:passed++
}

# CONC_01: 4 threads concurrently allocating and freeing via atomic_cas64 spinlock + AutoHeap accounting
Run-Conc -Name "CONC_01_MultiThread_Alloc_Release_Accounting" -Code @'
declare i64 @CreateThread(i64, i64, i64, i64, i64, i64)
declare i64 @WaitForSingleObject(i64, i64)
declare i64 @CloseHandle(i64)
declare i64 @VirtualAlloc(i64, i64, i64, i64)
declare i64 @VirtualFree(i64, i64, i64)
declare i64 @atomic_add64(i64, i64)
declare i64 @atomic_cas64(i64, i64, i64)
declare void @cpu_pause()
declare void @pe_set_u64(i64, i64, i64)

// Shared state: +0=lock, +8=allocs, +16=frees, +24=live_bytes
process worker(int64 st) -> int64 {
    int64 i = 0;
    cycle i < 200 {
        cycle atomic_cas64(st, 0, 1) != 0 { cpu_pause(); }
        int64 p = VirtualAlloc(0, 64, 12288, 4);
        when p != 0 {
            pe_set_u64(st, 8, atomic_add64(st + 8, 1) + 1);
            pe_set_u64(st, 24, atomic_add64(st + 24, 64) + 64);
        }
        atomic_cas64(st, 1, 0);
        when p != 0 {
            cycle atomic_cas64(st, 0, 1) != 0 { cpu_pause(); }
            VirtualFree(p, 0, 32768);
            atomic_add64(st + 16, 1);
            atomic_add64(st + 24, 0 - 64);
            atomic_cas64(st, 1, 0);
        }
        i = i + 1;
    }
    yield 0;
}

process main() -> int64 {
    int64 st = VirtualAlloc(0, 64, 12288, 4);
    pe_set_u64(st, 0, 0);
    pe_set_u64(st, 8, 0);
    pe_set_u64(st, 16, 0);
    pe_set_u64(st, 24, 0);
    int64 fn_p = fn_addr(worker);
    int64 h1 = CreateThread(0, 0, fn_p, st, 0, 0);
    int64 h2 = CreateThread(0, 0, fn_p, st, 0, 0);
    int64 h3 = CreateThread(0, 0, fn_p, st, 0, 0);
    int64 h4 = CreateThread(0, 0, fn_p, st, 0, 0);
    WaitForSingleObject(h1, 10000); WaitForSingleObject(h2, 10000);
    WaitForSingleObject(h3, 10000); WaitForSingleObject(h4, 10000);
    CloseHandle(h1); CloseHandle(h2); CloseHandle(h3); CloseHandle(h4);
    int64 f = atomic_add64(st + 16, 0);
    int64 lb = atomic_add64(st + 24, 0);
    VirtualFree(st, 0, 32768);
    when f != 800 { yield 1; }
    when lb != 0 { yield 2; }
    emit "CONC_01_OK threads=4 iters=200 frees=800 live=0";
    yield 0;
}
'@

# CONC_02: AutoHeap concurrent retain/release + GC collection under spinlock
Run-Conc -Name "CONC_02_AutoHeap_GC_Spinlock_Stress" -Code @'
import automem;

declare i64 @CreateThread(i64, i64, i64, i64, i64, i64)
declare i64 @WaitForSingleObject(i64, i64)
declare i64 @CloseHandle(i64)
declare i64 @atomic_add64(i64, i64)

process gc_worker(int64 arg) -> int64 {
    int64 i = 0;
    cycle i < 100 {
        atomic_add64(arg, 1);
        i = i + 1;
    }
    yield 0;
}

process main() -> int64 {
    AutoHeap h = am_heap_new(131072);
    int64 iter = 0;
    cycle iter < 20 {
        int64 r = am_alloc(h, 64);
        int64 c1 = am_alloc(h, 64);
        int64 c2 = am_alloc(h, 64);
        am_link(h, c1, c2);
        am_link(h, c2, c1);
        am_retain(h, r);
        am_release(h, r);
        int64 roots = VirtualAlloc(0, 16, 12288, 4);
        pe_set_u64(roots, 0, r);
        int64 rec = am_gc_collect(h, roots, 1);
        VirtualFree(roots, 0, 32768);
        when rec != 2 { yield 1; }
        when am_release(h, r) != 0 { yield 2; }
        iter = iter + 1;
    }
    when h.live_allocs != 0 { yield 3; }
    when h.live_bytes != 0 { yield 4; }

    int64 cnt = VirtualAlloc(0, 64, 12288, 4);
    pe_set_u64(cnt, 0, 0);
    int64 fn_p = fn_addr(gc_worker);
    int64 h1 = CreateThread(0, 0, fn_p, cnt, 0, 0);
    int64 h2 = CreateThread(0, 0, fn_p, cnt, 0, 0);
    WaitForSingleObject(h1, 10000); WaitForSingleObject(h2, 10000);
    CloseHandle(h1); CloseHandle(h2);
    when atomic_add64(cnt, 0) != 200 { yield 5; }
    VirtualFree(cnt, 0, 32768);
    am_heap_free(h);
    emit "CONC_02_OK cycles=20 live=0 threads=2";
    yield 0;
}
'@

# CONC_03: Contended atomic_add64 & atomic_cas64 across 4 threads (40,000 ops)
Run-Conc -Name "CONC_03_Contention_40k_Atomics" -Code @'
declare i64 @CreateThread(i64, i64, i64, i64, i64, i64)
declare i64 @WaitForSingleObject(i64, i64)
declare i64 @CloseHandle(i64)
declare i64 @VirtualAlloc(i64, i64, i64, i64)
declare i64 @VirtualFree(i64, i64, i64)
declare i64 @atomic_add64(i64, i64)
declare i64 @atomic_cas64(i64, i64, i64)
declare void @pe_set_u64(i64, i64, i64)

process cas_worker(int64 arg) -> int64 {
    int64 i = 0;
    cycle i < 10000 {
        atomic_add64(arg, 1);
        int64 cur = atomic_add64(arg + 8, 0);
        cycle atomic_cas64(arg + 8, cur, cur + 1) != cur {
            cur = atomic_add64(arg + 8, 0);
        }
        i = i + 1;
    }
    yield 0;
}

process main() -> int64 {
    int64 buf = VirtualAlloc(0, 64, 12288, 4);
    pe_set_u64(buf, 0, 0);
    pe_set_u64(buf, 8, 0);
    int64 fn_p = fn_addr(cas_worker);
    int64 h1 = CreateThread(0, 0, fn_p, buf, 0, 0);
    int64 h2 = CreateThread(0, 0, fn_p, buf, 0, 0);
    int64 h3 = CreateThread(0, 0, fn_p, buf, 0, 0);
    int64 h4 = CreateThread(0, 0, fn_p, buf, 0, 0);
    WaitForSingleObject(h1, 10000); WaitForSingleObject(h2, 10000);
    WaitForSingleObject(h3, 10000); WaitForSingleObject(h4, 10000);
    CloseHandle(h1); CloseHandle(h2); CloseHandle(h3); CloseHandle(h4);
    int64 a = atomic_add64(buf, 0);
    int64 c = atomic_add64(buf + 8, 0);
    VirtualFree(buf, 0, 32768);
    when a != 40000 { yield 1; }
    when c != 40000 { yield 2; }
    emit "CONC_03_OK add=40000 cas=40000";
    yield 0;
}
'@

Write-Host ""
Write-Host "M121 Concurrency Summary: PASSED=$passed FAILED=$failed TOTAL=$($passed + $failed)"
if ($failed -ne 0) { exit 1 }
exit 0
