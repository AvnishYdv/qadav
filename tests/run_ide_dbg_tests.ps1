# tests/run_ide_dbg_tests.ps1
# Deterministic E2E regression suite for ECO-03 IDE Debugger Step Integration
# Drives the REAL qadav_ide.exe Win32 GUI buttons + GetMessageA loop + qadav_dbg.exe.
# Tests:
#   D1: Breakpoint hit, live location, Regs/Locals/Backtrace inspection, resume
#   D2: Step Into (main:10 -> add:3 -> add:4)
#   D3a: Step Over call site (main:10 -> main:11, skipping add)
#   D3b: Step Over on callee yield (add:4 -> returns to main, RAX=0x2a)
#   D4: Step Out (add:3 -> returns to main:10)
#   D5: Invalid/stale breakpoint handling (lines 1, 999 rejected; valid line 10 still hits)
#   D6: Process exit during stepping session + clean state reset
#   D7: Live cancellation via Stop (407) + clean handle release
#   D8: Repeated 5x debug sessions without handle leaks (45/45 handles)
#   D9: UI responsiveness during debugging + concurrent Build/Debug rejection
#  D10: Live +BP (414) add & ClrBP (421) clear synced to active qadav_dbg session

param(
    [int]$ProcTimeoutMs = 20000
)

$ErrorActionPreference = "Stop"

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Text;

public static class IdeDbgHarness {
    public delegate bool EnumProc(IntPtr hwnd, IntPtr lparam);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc lpEnumFunc, IntPtr lParam);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetClassNameW(IntPtr hWnd, StringBuilder sb, int max);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowTextW(IntPtr hWnd, StringBuilder sb, int max);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hWnd);
    [DllImport("user32.dll")] public static extern IntPtr GetDlgItem(IntPtr hDlg, int nIDDlgItem);
    [DllImport("user32.dll")] public static extern bool PostMessageA(IntPtr hWnd, uint msg, IntPtr wp, IntPtr lp);
    [DllImport("user32.dll", CharSet = CharSet.Ansi)] public static extern IntPtr SendMessageTimeoutA(IntPtr hWnd, uint msg, IntPtr wp, StringBuilder lp, uint flags, uint timeout, out IntPtr result);
    [DllImport("user32.dll", CharSet = CharSet.Ansi)] public static extern IntPtr SendMessageA(IntPtr hWnd, uint msg, IntPtr wp, string lp);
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

    public static string ReadCtrlText(IntPtr hDlg, int ctrlId, uint timeoutMs = 250) {
        IntPtr hc = GetDlgItem(hDlg, ctrlId);
        if (hc == IntPtr.Zero) return "";
        var sb = new StringBuilder(65536);
        IntPtr res;
        IntPtr ok = SendMessageTimeoutA(hc, 0x000D, new IntPtr(sb.Capacity), sb, 0x0002, timeoutMs, out res);
        if (ok == IntPtr.Zero) return "<TIMEOUT>";
        return sb.ToString();
    }

    public static void SetCtrlText(IntPtr hDlg, int ctrlId, string txt) {
        IntPtr hc = GetDlgItem(hDlg, ctrlId);
        if (hc != IntPtr.Zero) SendMessageA(hc, 0x000C, IntPtr.Zero, txt); // WM_SETTEXT
    }

    public static bool PingWindow(IntPtr hDlg, uint timeoutMs = 250) {
        IntPtr res;
        IntPtr ok = SendMessageTimeoutW(hDlg, 0x0000, IntPtr.Zero, IntPtr.Zero, 0x0002, timeoutMs, out res);
        return ok != IntPtr.Zero;
    }

    public static bool ClickButton(IntPtr hDlg, int ctrlId) {
        IntPtr hc = GetDlgItem(hDlg, ctrlId);
        if (hc == IntPtr.Zero) return false;
        return PostMessageA(hc, 0x00F5, IntPtr.Zero, IntPtr.Zero); // BM_CLICK
    }
}
"@

$repoRoot = Split-Path -Parent $PSScriptRoot
Push-Location $repoRoot
try {
    $targetExe = Join-Path $repoRoot "bin\_ide_dbg_target.exe"
    & .\bin\qyn_native.exe tests\ide_dbg_target.ydv --ir-backend --debug -o $targetExe | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "Failed to build ide_dbg_target.ydv with --debug" }
    if (-not (Test-Path "$targetExe.qdbg")) { throw "Missing .qdbg symbol file" }

    # Line numbers in tests/ide_dbg_target.ydv:
    #   1: // comment (invalid BP)
    #   2: process add(int64 a, int64 b) -> int64 {
    #   3:     int64 s = a + b;
    #   4:     yield s;
    #   8:     int64 x = 19;
    #   9:     int64 y = 23;
    #  10:     int64 z = add(x, y);
    #  11:     emit "DBG_TARGET_Z="; emit z; emit "\n";
    #  12:     yield z;

    $ideExe = Join-Path $repoRoot "bin\qadav_ide.exe"

    function Assert-True([bool]$cond, [string]$msg) {
        if (-not $cond) { throw "ASSERT FAIL: $msg" }
    }

    function Wait-Status([IntPtr]$hDlg, [string]$substr, [int]$timeoutMs = 5000) {
        $sw = [Diagnostics.Stopwatch]::StartNew()
        while ($sw.ElapsedMilliseconds -lt $timeoutMs) {
            $s = [IdeDbgHarness]::ReadCtrlText($hDlg, 412, 200)
            if ($s.Contains($substr)) { return $s }
            Start-Sleep -Milliseconds 30
        }
        $last = [IdeDbgHarness]::ReadCtrlText($hDlg, 412, 200)
        throw "Timed out waiting for status containing '$substr' (last='$last')"
    }

    function Wait-OutContains([IntPtr]$hDlg, [string]$substr, [int]$timeoutMs = 5000) {
        $sw = [Diagnostics.Stopwatch]::StartNew()
        while ($sw.ElapsedMilliseconds -lt $timeoutMs) {
            $s = [IdeDbgHarness]::ReadCtrlText($hDlg, 405, 250)
            if ($s.Contains($substr)) { return $s }
            Start-Sleep -Milliseconds 30
        }
        $last = [IdeDbgHarness]::ReadCtrlText($hDlg, 405, 250)
        throw "Timed out waiting for output containing '$substr' (last len=$($last.Length))"
    }

    function Parse-Kv([string]$line) {
        $map = @{}
        foreach ($tok in ($line -split '\s+')) {
            if ($tok -match '^([a-zA-Z0-9_]+)=(.+)$') { $map[$matches[1]] = $matches[2] }
        }
        return $map
    }

    function Run-DbgCase([string]$name, [string[]]$ideArgs, [scriptblock]$script) {
        $soFile = Join-Path $repoRoot "bin\_ide_dbg_so.txt"
        $seFile = Join-Path $repoRoot "bin\_ide_dbg_se.txt"
        Remove-Item $soFile, $seFile -ErrorAction SilentlyContinue
        $p = Start-Process -FilePath $ideExe -ArgumentList $ideArgs -WindowStyle Hidden -RedirectStandardOutput $soFile -RedirectStandardError $seFile -PassThru
        [void]$p.Handle
        try {
            $hDlg = [IntPtr]::Zero
            $sw = [Diagnostics.Stopwatch]::StartNew()
            while ($sw.ElapsedMilliseconds -lt 6000 -and $hDlg -eq [IntPtr]::Zero -and -not $p.HasExited) {
                Start-Sleep -Milliseconds 25
                $hDlg = [IdeDbgHarness]::FindIdeDialog([uint32]$p.Id)
            }
            Assert-True ($hDlg -ne [IntPtr]::Zero) "$name IDE window did not appear"
            $extra = & $script $p $hDlg
            if (-not $p.WaitForExit($ProcTimeoutMs)) { throw "$name timed out waiting for IDE exit" }
            $p.WaitForExit(); $p.Refresh()
            $raw = if (Test-Path $soFile) { Get-Content $soFile -Raw } else { "" }
            $flat = ($raw -replace "`r?`n", "") -replace '\s+', ' '
            $idx = $flat.LastIndexOf("IDE_DBG_RESULT")
            Assert-True ($idx -ge 0) "$name missing IDE_DBG_RESULT. raw=$flat"
            $kv = Parse-Kv ($flat.Substring($idx))
            return [pscustomobject]@{ Name = $name; ExitCode = $p.ExitCode; Kv = $kv; Extra = $extra }
        } finally {
            if (-not $p.HasExited) { $p.Kill(); $p.WaitForExit(2000) | Out-Null }
            Remove-Item $soFile, $seFile -ErrorAction SilentlyContinue
        }
    }

    # D1: BP hit + location + regs/locals/bt + resume
    $d1 = Run-DbgCase "D1_BP_REGS_LOCALS_BT" @("--dbg-target=$targetExe", "--dbg-bps=10", "--dbg-auto-close") {
        param($p, $h)
        Wait-OutContains $h "Breakpoint #1 set at line 10" | Out-Null
        [void][IdeDbgHarness]::ClickButton($h, 419) # Cont
        $st = Wait-Status $h "loc=main:10"
        [void][IdeDbgHarness]::ClickButton($h, 420) # Regs + Locals + BT
        $st2 = Wait-Status $h "RIP=0x"
        Wait-OutContains $h "x = 19" | Out-Null
        Wait-OutContains $h "#0 main" | Out-Null
        [void][IdeDbgHarness]::ClickButton($h, 419) # Cont to exit
        return @{ S1 = $st; S2 = $st2 }
    }
    Assert-True ($d1.ExitCode -eq 0) "D1 exit=$($d1.ExitCode)"
    Assert-True ($d1.Kv["child_exit"] -eq "42") "D1 child_exit=$($d1.Kv["child_exit"])"
    Assert-True ([int64]$d1.Kv["bp_hits"] -eq 1) "D1 bp_hits=$($d1.Kv["bp_hits"])"
    Assert-True ($d1.Kv["regs"] -eq "1" -and $d1.Kv["locals"] -eq "1" -and $d1.Kv["bt"] -eq "1") "D1 inspect flags"
    Assert-True ($d1.Kv["h_open"] -eq $d1.Kv["h_close"]) "D1 handle leak $($d1.Kv["h_open"])/$($d1.Kv["h_close"])"
    Write-Host ("PASS D1_BP_REGS_LOCALS_BT loc=main:10 regs/locals/bt=1/1/1 exit={0} handles={1}/{2}" -f $d1.Kv["child_exit"], $d1.Kv["h_open"], $d1.Kv["h_close"])

    # D2: Step Into (main:10 -> add:3 -> add:4)
    $d2 = Run-DbgCase "D2_STEP_INTO" @("--dbg-target=$targetExe", "--dbg-bps=10", "--dbg-auto-close") {
        param($p, $h)
        Wait-OutContains $h "Breakpoint #1 set at line 10" | Out-Null
        [void][IdeDbgHarness]::ClickButton($h, 419) # Cont
        Wait-Status $h "loc=main:10" | Out-Null
        [void][IdeDbgHarness]::ClickButton($h, 416) # Step Into -> add:3
        $sa = Wait-Status $h "loc=add:3"
        [void][IdeDbgHarness]::ClickButton($h, 416) # Step Into -> add:4
        $sb = Wait-Status $h "loc=add:4"
        [void][IdeDbgHarness]::ClickButton($h, 419) # Cont
        return @{ SA = $sa; SB = $sb }
    }
    Assert-True ($d2.ExitCode -eq 0 -and $d2.Kv["child_exit"] -eq "42" -and $d2.Kv["h_open"] -eq $d2.Kv["h_close"]) "D2 failed"
    Write-Host ("PASS D2_STEP_INTO main:10->add:3->add:4 exit={0} handles={1}/{2}" -f $d2.Kv["child_exit"], $d2.Kv["h_open"], $d2.Kv["h_close"])

    # D3a: Step Over call site (main:10 -> main:11)
    $d3a = Run-DbgCase "D3A_STEP_OVER_CALL" @("--dbg-target=$targetExe", "--dbg-bps=10", "--dbg-auto-close") {
        param($p, $h)
        Wait-OutContains $h "Breakpoint #1 set at line 10" | Out-Null
        [void][IdeDbgHarness]::ClickButton($h, 419)
        Wait-Status $h "loc=main:10" | Out-Null
        [void][IdeDbgHarness]::ClickButton($h, 417) # Over -> skips add -> main:11
        $s11 = Wait-Status $h "loc=main:11"
        [void][IdeDbgHarness]::ClickButton($h, 419)
        return $s11
    }
    Assert-True ($d3a.ExitCode -eq 0 -and $d3a.Kv["child_exit"] -eq "42" -and $d3a.Kv["h_open"] -eq $d3a.Kv["h_close"]) "D3a failed"
    Write-Host ("PASS D3A_STEP_OVER_CALL main:10->main:11 exit={0} handles={1}/{2}" -f $d3a.Kv["child_exit"], $d3a.Kv["h_open"], $d3a.Kv["h_close"])

    # D3b: Step Over on callee yield line (add:4 -> returns to main with RAX=0x2a)
    $d3b = Run-DbgCase "D3B_STEP_OVER_RETURN" @("--dbg-target=$targetExe", "--dbg-bps=4", "--dbg-auto-close") {
        param($p, $h)
        Wait-OutContains $h "Breakpoint #1 set at line 4" | Out-Null
        [void][IdeDbgHarness]::ClickButton($h, 419)
        Wait-Status $h "loc=add:4" | Out-Null
        [void][IdeDbgHarness]::ClickButton($h, 417) # Over from yield s -> returns to main
        $sret = Wait-Status $h "loc=main:"
        [void][IdeDbgHarness]::ClickButton($h, 420) # Inspect regs -> expect RAX=0x2a
        $out = Wait-OutContains $h "RAX=0x2a"
        [void][IdeDbgHarness]::ClickButton($h, 419)
        return $sret
    }
    Assert-True ($d3b.ExitCode -eq 0 -and $d3b.Kv["child_exit"] -eq "42" -and $d3b.Kv["h_open"] -eq $d3b.Kv["h_close"]) "D3b failed"
    Write-Host ("PASS D3B_STEP_OVER_RETURN add:4->main RAX=0x2a exit={0} handles={1}/{2}" -f $d3b.Kv["child_exit"], $d3b.Kv["h_open"], $d3b.Kv["h_close"])

    # D4: Step Out (add:3 -> main:10)
    $d4 = Run-DbgCase "D4_STEP_OUT" @("--dbg-target=$targetExe", "--dbg-bps=3", "--dbg-auto-close") {
        param($p, $h)
        Wait-OutContains $h "Breakpoint #1 set at line 3" | Out-Null
        [void][IdeDbgHarness]::ClickButton($h, 419)
        Wait-Status $h "loc=add:3" | Out-Null
        [void][IdeDbgHarness]::ClickButton($h, 418) # Step Out -> main:10
        $sout = Wait-Status $h "loc=main:10"
        [void][IdeDbgHarness]::ClickButton($h, 419)
        return $sout
    }
    Assert-True ($d4.ExitCode -eq 0 -and $d4.Kv["child_exit"] -eq "42" -and $d4.Kv["h_open"] -eq $d4.Kv["h_close"]) "D4 failed"
    Write-Host ("PASS D4_STEP_OUT add:3->main:10 exit={0} handles={1}/{2}" -f $d4.Kv["child_exit"], $d4.Kv["h_open"], $d4.Kv["h_close"])

    # D5: Invalid/stale breakpoint handling
    $d5 = Run-DbgCase "D5_INVALID_BP" @("--dbg-target=$targetExe", "--dbg-bps=1,999,10", "--dbg-auto-close") {
        param($p, $h)
        Wait-OutContains $h "Breakpoint #1 set at line 10" | Out-Null
        [void][IdeDbgHarness]::ClickButton($h, 419)
        Wait-Status $h "loc=main:10" | Out-Null
        [void][IdeDbgHarness]::ClickButton($h, 419)
    }
    Assert-True ($d5.ExitCode -eq 0 -and $d5.Kv["invalid_bp"] -eq "1" -and $d5.Kv["bp_hits"] -eq "1" -and $d5.Kv["child_exit"] -eq "42") "D5 failed"
    Write-Host ("PASS D5_INVALID_BP invalid_bp={0} valid_bp_hit={1} exit={2} handles={3}/{4}" -f $d5.Kv["invalid_bp"], $d5.Kv["bp_hits"], $d5.Kv["child_exit"], $d5.Kv["h_open"], $d5.Kv["h_close"])

    # D6: Process exit during stepping session
    $d6 = Run-DbgCase "D6_EXIT_DURING_STEP" @("--dbg-target=$targetExe", "--dbg-bps=12", "--dbg-auto-close") {
        param($p, $h)
        Wait-OutContains $h "Breakpoint #1 set at line 12" | Out-Null
        [void][IdeDbgHarness]::ClickButton($h, 419)
        Wait-Status $h "loc=main:12" | Out-Null
        [void][IdeDbgHarness]::ClickButton($h, 416) # Step off yield z -> process exits 42
    }
    Assert-True ($d6.ExitCode -eq 0 -and $d6.Kv["child_exit"] -eq "42" -and $d6.Kv["h_open"] -eq $d6.Kv["h_close"]) "D6 failed"
    Write-Host ("PASS D6_EXIT_DURING_STEP exit={0} handles={1}/{2}" -f $d6.Kv["child_exit"], $d6.Kv["h_open"], $d6.Kv["h_close"])

    # D7: Live cancellation via Stop (407)
    $d7 = Run-DbgCase "D7_CANCEL_CLEANUP" @("--dbg-target=$targetExe", "--dbg-bps=10", "--dbg-auto-close") {
        param($p, $h)
        Wait-OutContains $h "Breakpoint #1 set at line 10" | Out-Null
        [void][IdeDbgHarness]::ClickButton($h, 419)
        Wait-Status $h "loc=main:10" | Out-Null
        [void][IdeDbgHarness]::ClickButton($h, 407) # Stop
    }
    Assert-True ($d7.ExitCode -eq 0 -and $d7.Kv["cancelled"] -eq "1" -and $d7.Kv["h_open"] -eq $d7.Kv["h_close"]) "D7 failed"
    Write-Host ("PASS D7_CANCEL_CLEANUP cancelled={0} handles={1}/{2}" -f $d7.Kv["cancelled"], $d7.Kv["h_open"], $d7.Kv["h_close"])

    # D8: Repeated 5x debug sessions without handle leaks
    $d8 = Run-DbgCase "D8_REPEAT_5X" @("--dbg-target=$targetExe", "--dbg-bps=10", "--dbg-repeat=5", "--dbg-auto-close") {
        param($p, $h)
        for ($i = 1; $i -le 5; $i++) {
            Wait-OutContains $h "Breakpoint #1 set at line 10" | Out-Null
            Start-Sleep -Milliseconds 60
            [void][IdeDbgHarness]::ClickButton($h, 419) # Cont -> hit BP
            Wait-Status $h "loc=main:10" | Out-Null
            [void][IdeDbgHarness]::ClickButton($h, 419) # Cont -> exit session $i
            if ($i -lt 5) {
                $sw = [Diagnostics.Stopwatch]::StartNew()
                while ($sw.ElapsedMilliseconds -lt 5000) {
                    $st = [IdeDbgHarness]::ReadCtrlText($h, 412, 200)
                    $out = [IdeDbgHarness]::ReadCtrlText($h, 405, 200)
                    if ($st.Contains("loc=-") -and -not $out.Contains("Hit breakpoint #1")) { break }
                    Start-Sleep -Milliseconds 30
                }
            }
        }
    }
    Assert-True ($d8.ExitCode -eq 0 -and $d8.Kv["sessions_done"] -eq "5" -and $d8.Kv["h_open"] -eq $d8.Kv["h_close"] -and [int64]$d8.Kv["h_open"] -eq 45) "D8 failed: sessions=$($d8.Kv["sessions_done"]) h=$($d8.Kv["h_open"])/$($d8.Kv["h_close"])"
    Write-Host ("PASS D8_REPEAT_5X sessions={0} handles={1}/{2}" -f $d8.Kv["sessions_done"], $d8.Kv["h_open"], $d8.Kv["h_close"])

    # D9: Responsiveness during debugging + concurrent Build/Debug busy rejection
    $d9 = Run-DbgCase "D9_RESPONSIVE_AND_BUSY" @("--dbg-target=$targetExe", "--dbg-bps=10", "--dbg-auto-close") {
        param($p, $h)
        Wait-OutContains $h "Breakpoint #1 set at line 10" | Out-Null
        [void][IdeDbgHarness]::ClickButton($h, 419)
        Wait-Status $h "loc=main:10" | Out-Null
        $swP = [Diagnostics.Stopwatch]::StartNew()
        $pingOk = [IdeDbgHarness]::PingWindow($h, 250)
        $swP.Stop()
        Assert-True ($pingOk -and $swP.ElapsedMilliseconds -lt 200) "D9 ping failed/slow: $($swP.ElapsedMilliseconds)ms"
        [void][IdeDbgHarness]::ClickButton($h, 415) # concurrent Debug -> busy_reject++
        Start-Sleep -Milliseconds 100
        [void][IdeDbgHarness]::ClickButton($h, 419) # Resume original session
        return $swP.ElapsedMilliseconds
    }
    Assert-True ($d9.ExitCode -eq 0 -and [int64]$d9.Kv["busy_rejects"] -ge 1 -and $d9.Kv["child_exit"] -eq "42" -and $d9.Kv["h_open"] -eq $d9.Kv["h_close"]) "D9 failed"
    Write-Host ("PASS D9_RESPONSIVE_AND_BUSY ping_ms={0} busy_rejects={1} exit={2} handles={3}/{4}" -f $d9.Extra, $d9.Kv["busy_rejects"], $d9.Kv["child_exit"], $d9.Kv["h_open"], $d9.Kv["h_close"])

    # D10: Live +BP (414) add & ClrBP (421) clear synchronization
    $d10 = Run-DbgCase "D10_LIVE_BP_SYNC" @("--dbg-target=$targetExe", "--dbg-auto-close") {
        param($p, $h)
        Wait-OutContains $h "Paused before entry" | Out-Null
        [IdeDbgHarness]::SetCtrlText($h, 413, "10")
        [void][IdeDbgHarness]::ClickButton($h, 414) # +BP 10
        Wait-OutContains $h "Breakpoint #1 set at line 10" | Out-Null
        Wait-Status $h "bps=1" | Out-Null
        [void][IdeDbgHarness]::ClickButton($h, 419) # Cont -> hits live BP 10
        Wait-Status $h "loc=main:10" | Out-Null
        [void][IdeDbgHarness]::ClickButton($h, 421) # ClrBP
        Wait-OutContains $h "Cleared 1 breakpoint" | Out-Null
        Wait-Status $h "bps=0" | Out-Null
        [void][IdeDbgHarness]::ClickButton($h, 419) # Cont -> exit
    }
    Assert-True ($d10.ExitCode -eq 0 -and $d10.Kv["bp_hits"] -eq "1" -and $d10.Kv["child_exit"] -eq "42" -and $d10.Kv["h_open"] -eq $d10.Kv["h_close"]) "D10 failed"
    Write-Host ("PASS D10_LIVE_BP_SYNC bp_hits={0} exit={1} handles={2}/{3}" -f $d10.Kv["bp_hits"], $d10.Kv["child_exit"], $d10.Kv["h_open"], $d10.Kv["h_close"])

    Write-Host "IDE_DBG_TESTS_RC=0"
    exit 0
} finally {
    Pop-Location
}
