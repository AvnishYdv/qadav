$ErrorActionPreference = "Stop"
$Root = (Resolve-Path "$PSScriptRoot\..").Path
Set-Location $Root
$Compiler = Join-Path $Root "bin\qyn_native.exe"
$Stdlib = Join-Path $Root "stdlib"
$Tmp = Join-Path $Root "TMP\m121_lifetime"
if (Test-Path $Tmp) { Remove-Item $Tmp -Recurse -Force }
New-Item -ItemType Directory -Force -Path $Tmp | Out-Null

$passed = 0
$failed = 0

function Run-Life {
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

# LIFE_01: Repeated Create/Destroy Cycles + Failed Alloc Cleanup + Double Destroy Safety
Run-Life -Name "LIFE_01_Create_Destroy_And_OOM_Cleanup" -Code @'
import memory;
import automem;

process main() -> int64 {
    // 1. Repeated MemTracker create/alloc/destroy cycles (zero leaks)
    int64 cyc = 0;
    cycle cyc < 50 {
        MemTracker t = mem_tracker_new(64);
        int64 p = mem_alloc_tracked(t, 128, 16);
        when p <= 0 { yield 1; }
        when mem_free_tracked(t, p) != 0 { yield 2; }
        mem_tracker_destroy(t);
        mem_tracker_destroy(t); // Double destroy is idempotent (slots == 0)
        cyc = cyc + 1;
    }

    // 2. Failed AutoHeap OOM allocation leaves live_bytes/live_allocs consistent
    AutoHeap h = am_heap_new(128);
    int64 ok1 = am_alloc(h, 96);
    when ok1 <= 0 { yield 3; }
    int64 fail_oom = am_alloc(h, 64);
    when fail_oom != 0 { yield 4; }
    when h.oom_rejects != 1 { yield 5; }
    when h.live_bytes != 96 { yield 6; }
    when am_release(h, ok1) != 0 { yield 7; }
    when am_release(h, ok1) != (0 - 2) { yield 8; }
    am_heap_free(h);
    am_heap_free(h); // Double heap free is idempotent

    // 3. QRegion double destroy & reset after destroy rejected cleanly
    QRegion r = region_new(256);
    int64 rp = region_alloc(r, 64);
    when rp <= 0 { yield 9; }
    when region_destroy(r) != 0 { yield 10; }
    when region_destroy(r) != (0 - 2) { yield 11; }
    when region_reset(r) != (0 - 1) { yield 12; }

    emit "LIFE_01_OK cycles=50 double_destroy=safe oom_clean=1";
    yield 0;
}
'@

# LIFE_02: Bounded WaitForSingleObject Timeout + Thread Cleanup (no hang)
Run-Life -Name "LIFE_02_Bounded_Timeout_And_Cleanup" -Code @'
declare i64 @CreateThread(i64, i64, i64, i64, i64, i64)
declare i64 @WaitForSingleObject(i64, i64)
declare i64 @CloseHandle(i64)
declare void @Sleep(i64)

process slow_worker(int64 arg) -> int64 {
    Sleep(40);
    yield 0;
}

process main() -> int64 {
    int64 fn_p = fn_addr(slow_worker);
    int64 h = CreateThread(0, 0, fn_p, 0, 0, 0);
    // Bounded 1ms wait should return WAIT_TIMEOUT (258)
    int64 w1 = WaitForSingleObject(h, 1);
    // Wait for completion so thread exits cleanly before process exit
    int64 w2 = WaitForSingleObject(h, 5000);
    CloseHandle(h);
    when w2 != 0 { yield 1; }
    when w1 != 258 ∧ w1 != 0 { yield 2; }
    emit "LIFE_02_OK bounded_wait=1";
    yield 0;
}
'@

Write-Host ""
Write-Host "M121 Lifetime Summary: PASSED=$passed FAILED=$failed TOTAL=$($passed + $failed)"
if ($failed -ne 0) { exit 1 }
exit 0
