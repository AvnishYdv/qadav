# tests/run_ide_bg_tests.ps1
# Deterministic regression suite for ECO-03 non-blocking background execution in qadav_ide.ydv
# Verifies:
#   1. Incremental stdout streaming while child is still running
#   2. Separate stdout & stderr capture without deadlock
#   3. Large stdout (>1024 B and >30 KB Win32 EDIT default) with zero capture truncation
#   4. Dual-pipe anti-deadlock stress (100 KB stderr + 50 KB stdout)
#   5. UI-thread responsiveness during long-running child + concurrent Build/Run busy rejection
#   6. Non-zero child exit code propagation (rc=37)
#   7. Live cancellation via real BM_CLICK on Stop button (407) + cleanup
#   8. Repeated sequential runs (10x) without leaked handles
#   9. Configurable timeout termination (rc=124, timed_out=1)
#  10. Failure path for nonexistent executable (launch_err!=0, rc=-1)

param(
    [int]$ProcTimeoutMs = 15000
)

$ErrorActionPreference = "Stop"

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Text;

public static class IdeBgHarness {
    public delegate bool EnumProc(IntPtr hwnd, IntPtr lparam);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc lpEnumFunc, IntPtr lParam);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassNameW(IntPtr hWnd, StringBuilder sb, int max);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowTextW(IntPtr hWnd, StringBuilder sb, int max);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern IntPtr GetDlgItem(IntPtr hDlg, int nIDDlgItem);
    [DllImport("user32.dll")] public static extern bool PostMessageA(IntPtr hWnd, uint msg, IntPtr wp, IntPtr lp);
    [DllImport("user32.dll", CharSet = CharSet.Ansi)] public static extern IntPtr SendMessageTimeoutA(IntPtr hWnd, uint msg, IntPtr wp, StringBuilder lp, uint flags, uint timeout, out IntPtr result);
    [DllImport("user32.dll")] public static extern IntPtr SendMessageTimeoutW(IntPtr hWnd, uint msg, IntPtr wp, IntPtr lp, uint flags, uint timeout, out IntPtr result);

    public static IntPtr FindIdeDialog(uint targetPid) {
        IntPtr found = IntPtr.Zero;
        EnumWindows((h, lp) => {
            uint pid;
            GetWindowThreadProcessId(h, out pid);
            if (pid == targetPid && IsWindowVisible(h)) {
                var cb = new StringBuilder(64);
                GetClassNameW(h, cb, 64);
                var sb = new StringBuilder(256);
                GetWindowTextW(h, sb, 256);
                if (cb.ToString() == "#32770" && sb.ToString().Contains("Qadav Desktop IDE")) {
                    found = h;
                    return false;
                }
            }
            return true;
        }, IntPtr.Zero);
        return found;
    }

    public static string ReadCtrlText(IntPtr hDlg, int ctrlId, uint timeoutMs) {
        IntPtr hc = GetDlgItem(hDlg, ctrlId);
        if (hc == IntPtr.Zero) return "";
        var sb = new StringBuilder(65536);
        IntPtr res;
        IntPtr ok = SendMessageTimeoutA(hc, 0x000D, new IntPtr(sb.Capacity), sb, 0x0002, timeoutMs, out res);
        if (ok == IntPtr.Zero) return "<TIMEOUT>";
        return sb.ToString();
    }

    public static bool PingWindow(IntPtr hDlg, uint timeoutMs) {
        IntPtr res;
        IntPtr ok = SendMessageTimeoutW(hDlg, 0x0000, IntPtr.Zero, IntPtr.Zero, 0x0002, timeoutMs, out res);
        return ok != IntPtr.Zero;
    }

    public static bool ClickButtonAsync(IntPtr hDlg, int ctrlId) {
        IntPtr hc = GetDlgItem(hDlg, ctrlId);
        if (hc == IntPtr.Zero) return false;
        return PostMessageA(hc, 0x00F5, IntPtr.Zero, IntPtr.Zero); // BM_CLICK
    }
}
"@

$repoRoot = Split-Path -Parent $PSScriptRoot
Push-Location $repoRoot
try {
    & .\bin\qyn_cli.exe build tests\ide_bg_test_child.ydv -o bin\_ide_bg_child.exe | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "Failed to build ide_bg_test_child.ydv (exit=$LASTEXITCODE)" }

    $ideExe = Join-Path $repoRoot "bin\qadav_ide.exe"
    $childExe = Join-Path $repoRoot "bin\_ide_bg_child.exe"
    if (-not (Test-Path $ideExe)) { throw "Missing $ideExe" }

    function Parse-Kv([string]$line) {
        $map = @{}
        foreach ($tok in ($line -split '\s+')) {
            if ($tok -match '^([a-zA-Z0-9_]+)=(.+)$') {
                $map[$matches[1]] = $matches[2]
            }
        }
        return $map
    }

    function Run-IdeBgCase([string]$name, [string[]]$ideArgs, [scriptblock]$whileRunning = $null) {
        $soFile = Join-Path $repoRoot "bin\_ide_t_out.txt"
        $seFile = Join-Path $repoRoot "bin\_ide_t_err.txt"
        Remove-Item $soFile, $seFile -ErrorAction SilentlyContinue
        $sw = [Diagnostics.Stopwatch]::StartNew()
        $p = Start-Process -FilePath $ideExe -ArgumentList $ideArgs -WindowStyle Hidden -RedirectStandardOutput $soFile -RedirectStandardError $seFile -PassThru
        [void]$p.Handle
        try {
            $hDlg = [IntPtr]::Zero
            $waitDlg = [Diagnostics.Stopwatch]::StartNew()
            while ($waitDlg.ElapsedMilliseconds -lt 6000 -and $hDlg -eq [IntPtr]::Zero -and -not $p.HasExited) {
                Start-Sleep -Milliseconds 25
                $hDlg = [IdeBgHarness]::FindIdeDialog([uint32]$p.Id)
            }
            $probeData = $null
            if ($whileRunning -ne $null -and $hDlg -ne [IntPtr]::Zero) {
                $probeData = & $whileRunning $p $hDlg
            }
            if (-not $p.WaitForExit($ProcTimeoutMs)) {
                throw "$name timed out waiting for IDE exit"
            }
            $p.WaitForExit()
            $p.Refresh()
            $sw.Stop()
            $raw = if (Test-Path $soFile) { Get-Content $soFile -Raw } else { "" }
            $lines = @($raw -split "`r?`n" | Where-Object { $_ -like "*IDE_BG_RESULT*" })
            # Qadav emit prints each token on its own line in some paths; flatten all whitespace into one line for KV parsing
            $flat = ($raw -replace "`r?`n", "") -replace '\s+', ' '
            $idx = $flat.LastIndexOf("IDE_BG_RESULT")
            if ($idx -lt 0) { throw "$name missing IDE_BG_RESULT. raw=$flat" }
            $kv = Parse-Kv ($flat.Substring($idx))
            return [pscustomobject]@{
                Name = $name
                ExitCode = $p.ExitCode
                ElapsedMs = $sw.ElapsedMilliseconds
                Kv = $kv
                Raw = $flat
                Probe = $probeData
            }
        } finally {
            if (-not $p.HasExited) { $p.Kill(); $p.WaitForExit(2000) | Out-Null }
            Remove-Item $soFile, $seFile -ErrorAction SilentlyContinue
        }
    }

    function Assert-True([bool]$cond, [string]$msg) {
        if (-not $cond) { throw "ASSERT FAIL: $msg" }
    }

    # 1. Incremental stdout streaming (must observe CHUNK_1 in live EDIT control BEFORE exit!)
    $r1 = Run-IdeBgCase "T1_INCREMENTAL" @("--bg-cmd=`"$childExe incremental`"", "--bg-auto-close") {
        param($proc, $hDlg)
        $sawEarly = $false
        $swP = [Diagnostics.Stopwatch]::StartNew()
        while ($swP.ElapsedMilliseconds -lt 1500 -and -not $proc.HasExited) {
            Start-Sleep -Milliseconds 40
            $txt = [IdeBgHarness]::ReadCtrlText($hDlg, 405, 150)
            if ($txt.Contains("CHUNK_1") -and -not $txt.Contains("[done")) {
                $sawEarly = $true
                break
            }
        }
        return @{ SawEarlyChunk = $sawEarly }
    }
    Assert-True ($r1.ExitCode -eq 0) "T1 exit=$($r1.ExitCode)"
    Assert-True ($r1.Kv["rc"] -eq "0") "T1 rc=$($r1.Kv["rc"])"
    Assert-True ([int64]$r1.Kv["out_bytes"] -eq 24) "T1 out_bytes=$($r1.Kv["out_bytes"])"
    Assert-True ([int64]$r1.Kv["notifs"] -ge 2) "T1 notifs=$($r1.Kv["notifs"])"
    Assert-True ($r1.Kv["h_open"] -eq $r1.Kv["h_close"]) "T1 handle leak $($r1.Kv["h_open"])/$($r1.Kv["h_close"])"
    Assert-True ($r1.Probe.SawEarlyChunk) "T1 did not observe incremental CHUNK_1 before child exited"
    Write-Host ("PASS T1_INCREMENTAL rc={0} out={1} notifs={2} out_handled={3} early_stream={4} handles={5}/{6}" -f $r1.Kv["rc"], $r1.Kv["out_bytes"], $r1.Kv["notifs"], $r1.Kv["out_handled"], $r1.Probe.SawEarlyChunk, $r1.Kv["h_open"], $r1.Kv["h_close"])

    # 2. Separate stdout & stderr capture
    $r2 = Run-IdeBgCase "T2_STDERR" @("--bg-cmd=`"$childExe stderr`"", "--bg-auto-close")
    Assert-True ($r2.ExitCode -eq 0) "T2 exit=$($r2.ExitCode)"
    Assert-True ($r2.Kv["rc"] -eq "0") "T2 rc=$($r2.Kv["rc"])"
    Assert-True ([int64]$r2.Kv["out_bytes"] -eq 12) "T2 out_bytes=$($r2.Kv["out_bytes"])"
    Assert-True ([int64]$r2.Kv["err_bytes"] -eq 12) "T2 err_bytes=$($r2.Kv["err_bytes"])"
    Assert-True ($r2.Kv["h_open"] -eq $r2.Kv["h_close"]) "T2 handle leak"
    Write-Host ("PASS T2_STDERR rc={0} out={1} err={2} handles={3}/{4}" -f $r2.Kv["rc"], $r2.Kv["out_bytes"], $r2.Kv["err_bytes"], $r2.Kv["h_open"], $r2.Kv["h_close"])

    # 3. Large stdout (>1024B and >30KB EDIT cap)
    $r3 = Run-IdeBgCase "T3_LARGE_200KB" @("--bg-cmd=`"$childExe large`"", "--bg-auto-close")
    Assert-True ($r3.ExitCode -eq 0) "T3 exit=$($r3.ExitCode)"
    Assert-True ($r3.Kv["rc"] -eq "0") "T3 rc=$($r3.Kv["rc"])"
    Assert-True ([int64]$r3.Kv["out_bytes"] -eq 200000) "T3 out_bytes=$($r3.Kv["out_bytes"])"
    Assert-True ($r3.Kv["trunc"] -eq "0") "T3 trunc=$($r3.Kv["trunc"])"
    Assert-True ($r3.Kv["h_open"] -eq $r3.Kv["h_close"]) "T3 handle leak"
    Write-Host ("PASS T3_LARGE_200KB rc={0} out={1} trunc={2} ms={3} handles={4}/{5}" -f $r3.Kv["rc"], $r3.Kv["out_bytes"], $r3.Kv["trunc"], $r3.Kv["ms"], $r3.Kv["h_open"], $r3.Kv["h_close"])

    # 4. Dual-pipe anti-deadlock stress (100 KB stderr + 50 KB stdout)
    $r4 = Run-IdeBgCase "T4_DUAL_PIPE_STRESS" @("--bg-cmd=`"$childExe large_stderr`"", "--bg-auto-close")
    Assert-True ($r4.ExitCode -eq 0) "T4 exit=$($r4.ExitCode)"
    Assert-True ($r4.Kv["rc"] -eq "0") "T4 rc=$($r4.Kv["rc"])"
    Assert-True ([int64]$r4.Kv["err_bytes"] -eq 100000) "T4 err_bytes=$($r4.Kv["err_bytes"])"
    Assert-True ([int64]$r4.Kv["out_bytes"] -eq 50000) "T4 out_bytes=$($r4.Kv["out_bytes"])"
    Assert-True ($r4.Kv["trunc"] -eq "0") "T4 trunc=$($r4.Kv["trunc"])"
    Assert-True ($r4.Kv["h_open"] -eq $r4.Kv["h_close"]) "T4 handle leak"
    Write-Host ("PASS T4_DUAL_PIPE_STRESS rc={0} out={1} err={2} trunc={3} handles={4}/{5}" -f $r4.Kv["rc"], $r4.Kv["out_bytes"], $r4.Kv["err_bytes"], $r4.Kv["trunc"], $r4.Kv["h_open"], $r4.Kv["h_close"])

    # 5. Long-running child UI responsiveness + concurrent Build/Run busy rejection
    $r5 = Run-IdeBgCase "T5_RESPONSIVE_AND_BUSY" @("--bg-cmd=`"$childExe slow`"", "--bg-auto-close") {
        param($proc, $hDlg)
        Start-Sleep -Milliseconds 150
        $swPing = [Diagnostics.Stopwatch]::StartNew()
        $pingOk = [IdeBgHarness]::PingWindow($hDlg, 250)
        $swPing.Stop()
        # Trigger concurrent Run (404) and Build (403) clicks while child is still sleeping
        [void][IdeBgHarness]::ClickButtonAsync($hDlg, 404)
        [void][IdeBgHarness]::ClickButtonAsync($hDlg, 403)
        return @{ PingOk = $pingOk; PingMs = $swPing.ElapsedMilliseconds }
    }
    Assert-True ($r5.ExitCode -eq 0) "T5 exit=$($r5.ExitCode)"
    Assert-True ($r5.Probe.PingOk) "T5 UI ping failed during slow child"
    Assert-True ($r5.Probe.PingMs -lt 200) "T5 UI ping too slow: $($r5.Probe.PingMs)ms"
    Assert-True ([int64]$r5.Kv["busy_rejects"] -ge 2) "T5 busy_rejects=$($r5.Kv["busy_rejects"])"
    Assert-True ($r5.Kv["rc"] -eq "0") "T5 rc=$($r5.Kv["rc"])"
    Assert-True ($r5.Kv["h_open"] -eq $r5.Kv["h_close"]) "T5 handle leak"
    Write-Host ("PASS T5_RESPONSIVE_AND_BUSY ping_ms={0} busy_rejects={1} rc={2} handles={3}/{4}" -f $r5.Probe.PingMs, $r5.Kv["busy_rejects"], $r5.Kv["rc"], $r5.Kv["h_open"], $r5.Kv["h_close"])

    # 6. Non-zero exit code propagation
    $r6 = Run-IdeBgCase "T6_EXIT37" @("--bg-cmd=`"$childExe exit37`"", "--bg-auto-close")
    Assert-True ($r6.ExitCode -eq 0) "T6 ide exit=$($r6.ExitCode)"
    Assert-True ($r6.Kv["rc"] -eq "37") "T6 child rc=$($r6.Kv["rc"])"
    Assert-True ($r6.Kv["h_open"] -eq $r6.Kv["h_close"]) "T6 handle leak"
    Write-Host ("PASS T6_EXIT37 child_rc={0} handles={1}/{2}" -f $r6.Kv["rc"], $r6.Kv["h_open"], $r6.Kv["h_close"])

    # 7. Cancellation via real BM_CLICK on Stop button (407)
    $r7 = Run-IdeBgCase "T7_CANCEL_STOP" @("--bg-cmd=`"$childExe sleep10`"", "--bg-auto-close") {
        param($proc, $hDlg)
        Start-Sleep -Milliseconds 250
        [void][IdeBgHarness]::ClickButtonAsync($hDlg, 407)
        return @{}
    }
    Assert-True ($r7.ExitCode -eq 0) "T7 exit=$($r7.ExitCode)"
    Assert-True ($r7.Kv["cancelled"] -eq "1") "T7 cancelled=$($r7.Kv["cancelled"])"
    Assert-True ($r7.Kv["rc"] -eq "130") "T7 rc=$($r7.Kv["rc"])"
    Assert-True ($r7.ElapsedMs -lt 3500) "T7 took too long: $($r7.ElapsedMs)ms"
    Assert-True ($r7.Kv["h_open"] -eq $r7.Kv["h_close"]) "T7 handle leak"
    Write-Host ("PASS T7_CANCEL_STOP cancelled={0} rc={1} elapsed_ms={2} handles={3}/{4}" -f $r7.Kv["cancelled"], $r7.Kv["rc"], $r7.ElapsedMs, $r7.Kv["h_open"], $r7.Kv["h_close"])

    # 8. Repeated 10x sequential runs without leaked handles
    $r8 = Run-IdeBgCase "T8_REPEAT_10X" @("--bg-cmd=`"$childExe quick`"", "--bg-repeat=10", "--bg-auto-close")
    Assert-True ($r8.ExitCode -eq 0) "T8 exit=$($r8.ExitCode)"
    Assert-True ($r8.Kv["jobs_done"] -eq "10") "T8 jobs_done=$($r8.Kv["jobs_done"])"
    Assert-True ($r8.Kv["h_open"] -eq $r8.Kv["h_close"]) "T8 handle leak $($r8.Kv["h_open"])/$($r8.Kv["h_close"])"
    Assert-True ([int64]$r8.Kv["h_open"] -eq 70) "T8 expected 70 handles (7*10), got $($r8.Kv["h_open"])"
    Write-Host ("PASS T8_REPEAT_10X jobs_done={0} handles={1}/{2} elapsed_ms={3}" -f $r8.Kv["jobs_done"], $r8.Kv["h_open"], $r8.Kv["h_close"], $r8.ElapsedMs)

    # 9. Timeout enforcement
    $r9 = Run-IdeBgCase "T9_TIMEOUT" @("--bg-cmd=`"$childExe sleep10`"", "--bg-timeout-ms=300", "--bg-auto-close")
    Assert-True ($r9.ExitCode -eq 0) "T9 exit=$($r9.ExitCode)"
    Assert-True ($r9.Kv["timed_out"] -eq "1") "T9 timed_out=$($r9.Kv["timed_out"])"
    Assert-True ($r9.Kv["rc"] -eq "124") "T9 rc=$($r9.Kv["rc"])"
    Assert-True ($r9.ElapsedMs -lt 3500) "T9 took too long: $($r9.ElapsedMs)ms"
    Assert-True ($r9.Kv["h_open"] -eq $r9.Kv["h_close"]) "T9 handle leak"
    Write-Host ("PASS T9_TIMEOUT timed_out={0} rc={1} elapsed_ms={2} handles={3}/{4}" -f $r9.Kv["timed_out"], $r9.Kv["rc"], $r9.ElapsedMs, $r9.Kv["h_open"], $r9.Kv["h_close"])

    # 10. Failure path: nonexistent executable
    $r10 = Run-IdeBgCase "T10_LAUNCH_FAIL" @("--bg-cmd=`"bin\__nonexistent_qadav_tool__.exe`"", "--bg-auto-close")
    Assert-True ($r10.ExitCode -eq 0) "T10 ide exit=$($r10.ExitCode)"
    Assert-True ($r10.Kv["rc"] -eq "-1") "T10 rc=$($r10.Kv["rc"])"
    Assert-True ([int64]$r10.Kv["launch_err"] -ne 0) "T10 launch_err=$($r10.Kv["launch_err"])"
    Assert-True ($r10.Kv["h_open"] -eq $r10.Kv["h_close"]) "T10 handle leak"
    Write-Host ("PASS T10_LAUNCH_FAIL rc={0} launch_err={1} handles={2}/{3}" -f $r10.Kv["rc"], $r10.Kv["launch_err"], $r10.Kv["h_open"], $r10.Kv["h_close"])

    Write-Host "IDE_BG_TESTS_RC=0"
    exit 0
} finally {
    Pop-Location
}
