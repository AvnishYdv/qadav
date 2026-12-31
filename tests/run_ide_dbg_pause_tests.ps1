# tests/run_ide_dbg_pause_tests.ps1
# Deterministic P1-P12 verification suite for ECO-03 asynchronous Pause-while-running
# Tests real Win32 DEBUG_EVENT delivery, DebugBreakProcess, anonymous pipes, and IDE Pause (422) vs Stop (407).

param(
    [int]$ProcTimeoutMs = 15000
)

$ErrorActionPreference = "Stop"

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Text;

public static class PauseHarness {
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

    public static string ReadCtrl(IntPtr hDlg, int id, uint timeoutMs = 250) {
        IntPtr hc = GetDlgItem(hDlg, id);
        if (hc == IntPtr.Zero) return "";
        var sb = new StringBuilder(65536);
        IntPtr res;
        IntPtr ok = SendMessageTimeoutA(hc, 0x000D, new IntPtr(sb.Capacity), sb, 0x0002, timeoutMs, out res);
        return (ok == IntPtr.Zero) ? "<TIMEOUT>" : sb.ToString();
    }

    public static bool Click(IntPtr hDlg, int id) {
        IntPtr hc = GetDlgItem(hDlg, id);
        if (hc == IntPtr.Zero) return false;
        return PostMessageA(hc, 0x00F5, IntPtr.Zero, IntPtr.Zero);
    }

    public static bool Ping(IntPtr hDlg, uint timeoutMs = 250) {
        IntPtr res;
        return SendMessageTimeoutW(hDlg, 0x0000, IntPtr.Zero, IntPtr.Zero, 0x0002, timeoutMs, out res) != IntPtr.Zero;
    }

    public static System.Threading.Thread StartReader(System.IO.StreamReader reader, StringBuilder sb, object sync) {
        var t = new System.Threading.Thread(() => {
            char[] buf = new char[256];
            try {
                while (true) {
                    int n = reader.Read(buf, 0, buf.Length);
                    if (n <= 0) break;
                    lock (sync) { sb.Append(buf, 0, n); }
                }
            } catch {}
        });
        t.IsBackground = true;
        t.Start();
        return t;
    }
}
"@

$repoRoot = Split-Path -Parent $PSScriptRoot
$dbgExe = Join-Path $repoRoot "bin\qadav_dbg.exe"
$ideExe = Join-Path $repoRoot "bin\qadav_ide.exe"
$tgtBase = Join-Path $repoRoot "bin\_dbg_pause_tgt.exe"
$tgtInstant = Join-Path $repoRoot "bin\_dbg_pause_instant.exe"
$tgtBpAfter = Join-Path $repoRoot "bin\_dbg_pause_bpafter.exe"
$tgtStepSlp = Join-Path $repoRoot "bin\_dbg_pause_stepslp.exe"

function Assert-True([bool]$cond, [string]$msg) {
    if (-not $cond) { throw "ASSERT FAIL: $msg" }
}

# Build a small pure-.ydv wrapper executable for each mode (since qadav_dbg takes <target.exe> without args)
function Build-ModeTarget([string]$mode, [string]$outExe) {
    $src = Join-Path $repoRoot "bin\_pt_$mode.ydv"
    if ($mode -eq "long") {
        @'
declare i64 @Sleep(i64)
process main() -> int64 {
    emit "START_LONG\n";
    int64 i = 0;
    cycle i < 20 {
        emit "TICK_"; emit i; emit "\n";
        Sleep(100);
        i = i + 1;
    }
    emit "DONE_LONG\n";
    yield 42;
}
'@ | Set-Content $src -Encoding ASCII
    } elseif ($mode -eq "instant") {
        @'
process main() -> int64 {
    emit "INSTANT_OK\n";
    yield 7;
}
'@ | Set-Content $src -Encoding ASCII
    } elseif ($mode -eq "bpafter") {
        @'
declare i64 @Sleep(i64)
process hit_me(int64 v) -> int64 {
    int64 r = v + 0;
    yield r;
}
process main() -> int64 {
    emit "BEFORE_SLEEP\n";
    Sleep(700);
    int64 h = hit_me(42);
    emit "AFTER_BP="; emit h; emit "\n";
    yield h;
}
'@ | Set-Content $src -Encoding ASCII
    } elseif ($mode -eq "stepslp") {
        @'
declare i64 @Sleep(i64)
process slow_work(int64 v) -> int64 {
    emit "SLOW_WORK_IN\n";
    Sleep(700);
    emit "SLOW_WORK_OUT\n";
    yield v;
}
process main() -> int64 {
    int64 x = 42;
    int64 w = slow_work(x);
    emit "STEP_SLEEP_DONE="; emit w; emit "\n";
    yield w;
}
'@ | Set-Content $src -Encoding ASCII
    }
    & (Join-Path $repoRoot "bin\qyn_native.exe") $src --ir-backend --debug -o $outExe | Out-Null
    Assert-True ($LASTEXITCODE -eq 0 -and (Test-Path "$outExe.qdbg")) "Failed compiling $mode target"
}

function Start-DbgPipe([string]$targetExe) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $dbgExe
    $psi.Arguments = "`"$targetExe`""
    $psi.UseShellExecute = $false
    $psi.RedirectStandardInput = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $true
    $p = New-Object System.Diagnostics.Process
    $p.StartInfo = $psi
    $sb = New-Object System.Text.StringBuilder
    $sync = New-Object object
    $handler = {
        param($sender, $e)
        if ($e.Data -ne $null) {
            [System.Threading.Monitor]::Enter($sync)
            try { [void]$sb.AppendLine($e.Data) } finally { [System.Threading.Monitor]::Exit($sync) }
        }
    }
    $outTask = $null
    Assert-True ($p.Start()) "Failed starting qadav_dbg"
    $readerThread = [PauseHarness]::StartReader($p.StandardOutput, $sb, $sync)
    return @{ Proc = $p; Buf = $sb; Sync = $sync; Reader = $readerThread }
}

function Get-DbgText($sess) {
    [System.Threading.Monitor]::Enter($sess.Sync)
    try { return $sess.Buf.ToString() } finally { [System.Threading.Monitor]::Exit($sess.Sync) }
}

function Wait-DbgText($sess, [string]$sub, [int]$ms = 5000) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.ElapsedMilliseconds -lt $ms) {
        $t = Get-DbgText $sess
        if ($t.Contains($sub)) { return $t }
        Start-Sleep -Milliseconds 20
    }
    throw "Timed out waiting for '$sub' in debugger output: $(Get-DbgText $sess)"
}

function Send-Dbg($sess, [string]$txt) {
    $sess.Proc.StandardInput.Write($txt)
    $sess.Proc.StandardInput.Flush()
}

function Close-Dbg($sess) {
    try { if (-not $sess.Proc.HasExited) { $sess.Proc.Kill(); $sess.Proc.WaitForExit(2000) | Out-Null } } catch {}
    try { [void]$sess.Reader.Join(1000) } catch {}
}

function Start-IdeDbg([string[]]$ideArgs, [string]$soFile) {
    Remove-Item $soFile, "$soFile.err" -ErrorAction SilentlyContinue
    if ($ideArgs -and $ideArgs.Count -gt 0) {
        $p = Start-Process -FilePath $ideExe -ArgumentList $ideArgs -WorkingDirectory $repoRoot -WindowStyle Hidden -RedirectStandardOutput $soFile -RedirectStandardError "$soFile.err" -PassThru
    } else {
        $p = Start-Process -FilePath $ideExe -WorkingDirectory $repoRoot -WindowStyle Hidden -RedirectStandardOutput $soFile -RedirectStandardError "$soFile.err" -PassThru
    }
    [void]$p.Handle
    $h = [IntPtr]::Zero
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.ElapsedMilliseconds -lt 6000 -and $h -eq [IntPtr]::Zero -and -not $p.HasExited) {
        Start-Sleep -Milliseconds 25
        $h = [PauseHarness]::FindIdeDialog([uint32]$p.Id)
    }
    Assert-True ($h -ne [IntPtr]::Zero) "IDE window did not appear"
    return @{ Proc = $p; Hwnd = $h; Out = $soFile }
}

function Wait-Ctrl($h, [int]$id, [string]$sub, [int]$ms = 6000) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.ElapsedMilliseconds -lt $ms) {
        $t = [PauseHarness]::ReadCtrl($h, $id, 250)
        if ($t.Contains($sub)) { return $t }
        Start-Sleep -Milliseconds 25
    }
    throw "Timed out waiting for ctrl $id containing '$sub' (last='$([PauseHarness]::ReadCtrl($h, $id, 200))')"
}

function Parse-LastKv([string]$soFile, [string]$tag) {
    $raw = if (Test-Path $soFile) { Get-Content $soFile -Raw } else { "" }
    $flat = ($raw -replace "`r?`n", "") -replace '\s+', ' '
    $idx = $flat.LastIndexOf($tag)
    Assert-True ($idx -ge 0) "Missing $tag in stdout: $flat"
    $m = @{}
    foreach ($tok in ($flat.Substring($idx) -split '\s+')) {
        if ($tok -match '^([a-zA-Z0-9_]+)=(.+)$') { $m[$matches[1]] = $matches[2] }
    }
    return $m
}

Push-Location $repoRoot
try {
    Build-ModeTarget "long" $tgtBase
    Build-ModeTarget "instant" $tgtInstant
    Build-ModeTarget "bpafter" $tgtBpAfter
    Build-ModeTarget "stepslp" $tgtStepSlp

    # P1 & P2: Long-running target actually suspends on async pause, then resumes & exits 42
    $s1 = Start-DbgPipe $tgtBase
    try {
        Wait-DbgText $s1 "Paused before entry" | Out-Null
        Send-Dbg $s1 "c`n"
        Wait-DbgText $s1 "TICK_1" | Out-Null
        $swP = [Diagnostics.Stopwatch]::StartNew()
        Send-Dbg $s1 "pause`n"
        Wait-DbgText $s1 "Paused by user request" 3000 | Out-Null
        $swP.Stop()
        $tFrozen = Get-DbgText $s1
        $ticksBefore = ([regex]::Matches($tFrozen, "TICK_")).Count
        Assert-True ($ticksBefore -lt 18) "P1 target ran too close to completion before pause (ticks=$ticksBefore)"
        Start-Sleep -Milliseconds 500
        $tAfterWait = Get-DbgText $s1
        $ticksAfter = ([regex]::Matches($tAfterWait, "TICK_")).Count
        Assert-True ($ticksAfter -eq $ticksBefore) "P1 target kept running while paused! ($ticksBefore -> $ticksAfter)"
        Write-Host ("PASS P1_ASYNC_PAUSE_SUSPENDS pause_ms={0} ticks_frozen={1}/{2}" -f $swP.ElapsedMilliseconds, $ticksBefore, $ticksAfter)

        # P2: Continue after pause resumes & exits cleanly with code 42 (no re-trap)
        Send-Dbg $s1 "c`n"
        Assert-True ($s1.Proc.WaitForExit(6000)) "P2 did not exit after Continue"
        [void]$s1.Reader.Join(1000)
        $tEnd = Get-DbgText $s1
        Assert-True ($tEnd.Contains("DONE_LONG") -and $tEnd.Contains("Process exited with code=42")) "P2 missing DONE_LONG/exit=42"
        $pauseCount = ([regex]::Matches($tEnd, "Paused by user request")).Count
        Assert-True ($pauseCount -eq 1) "P2 re-trapped on injected break ($pauseCount times)"
        Write-Host ("PASS P2_CONTINUE_AFTER_PAUSE exit={0} pauses={1}" -f $s1.Proc.ExitCode, $pauseCount)
    } finally { Close-Dbg $s1 }

    # P3 & P4: Pause with user INT3 breakpoint armed elsewhere; BP stays intact and hits normally
    $s3 = Start-DbgPipe $tgtBpAfter
    try {
        Wait-DbgText $s3 "Paused before entry" | Out-Null
        Send-Dbg $s3 "b 3`n"
        Wait-DbgText $s3 "Breakpoint #1 set at line 3" | Out-Null
        Send-Dbg $s3 "c`n"
        Wait-DbgText $s3 "BEFORE_SLEEP" | Out-Null
        Send-Dbg $s3 "pause`n"
        Wait-DbgText $s3 "Paused by user request" 3000 | Out-Null
        Send-Dbg $s3 "bl`n"
        $tbl = Wait-DbgText $s3 "#1 line 3" 2000
        Write-Host "PASS P3_PAUSE_PRESERVES_USER_BP bp_intact=1"

        Send-Dbg $s3 "c`n"
        Wait-DbgText $s3 "Hit breakpoint #1 at hit_me line 3" 3000 | Out-Null
        Send-Dbg $s3 "c`n"
        Assert-True ($s3.Proc.WaitForExit(4000)) "P4 did not exit"
        [void]$s3.Reader.Join(1000)
        Assert-True ((Get-DbgText $s3).Contains("AFTER_BP=42") -and $s3.Proc.ExitCode -eq 42) "P4 wrong result"
        Write-Host "PASS P4_ARMED_BP_HITS_AFTER_PAUSE exit=42"
    } finally { Close-Dbg $s3 }

    # P5: Pause while Step Over (temp BP / step_mode=2) is active inside sleeping callee
    $s5 = Start-DbgPipe $tgtStepSlp
    try {
        Wait-DbgText $s5 "Paused before entry" | Out-Null
        Send-Dbg $s5 "b 10`n"
        Wait-DbgText $s5 "Breakpoint #1 set at line 10" | Out-Null
        Send-Dbg $s5 "c`n"
        Wait-DbgText $s5 "Hit breakpoint #1 at main line 10" | Out-Null
        Send-Dbg $s5 "n`n" # Step Over slow_work (plants temp BP at return addr while sleeping 700ms!)
        Wait-DbgText $s5 "SLOW_WORK_IN" 3000 | Out-Null
        Send-Dbg $s5 "pause`n"
        Wait-DbgText $s5 "Paused by user request" 3000 | Out-Null
        Send-Dbg $s5 "c`n" # Resume cleanly with no stale TF/temp BP
        Assert-True ($s5.Proc.WaitForExit(4000)) "P5 did not exit"
        [void]$s5.Reader.Join(1000)
        Assert-True ((Get-DbgText $s5).Contains("STEP_SLEEP_DONE=42") -and $s5.Proc.ExitCode -eq 42) "P5 failed"
        Write-Host "PASS P5_PAUSE_DURING_STEP_OVER exit=42"
    } finally { Close-Dbg $s5 }

    # P6: Repeated pause requests (no duplicate injected breaks / corrupted state)
    $s6 = Start-DbgPipe $tgtBase
    try {
        Wait-DbgText $s6 "Paused before entry" | Out-Null
        Send-Dbg $s6 "c`n"
        Wait-DbgText $s6 "TICK_1" | Out-Null
        Send-Dbg $s6 "pause`npause`n"
        Wait-DbgText $s6 "Paused by user request" 3000 | Out-Null
        Start-Sleep -Milliseconds 150
        $t6 = Get-DbgText $s6
        $p6c = ([regex]::Matches($t6, "Paused by user request")).Count
        Assert-True ($p6c -eq 1) "P6 expected 1 pause break, got $p6c"
        Send-Dbg $s6 "c`n"
        Assert-True ($s6.Proc.WaitForExit(6000)) "P6 did not exit"
        [void]$s6.Reader.Join(1000)
        Write-Host ("PASS P6_REPEATED_PAUSE pauses={0} exit={1}" -f $p6c, $s6.Proc.ExitCode)
    } finally { Close-Dbg $s6 }

    # P7: Target exits immediately before/during pause
    $s7 = Start-DbgPipe $tgtInstant
    try {
        Wait-DbgText $s7 "Paused before entry" | Out-Null
        Send-Dbg $s7 "c`n"
        Send-Dbg $s7 "pause`n"
        Assert-True ($s7.Proc.WaitForExit(4000)) "P7 did not exit"
        [void]$s7.Reader.Join(1000)
        $t7 = Get-DbgText $s7
        Assert-True ($t7.Contains("INSTANT_OK") -and $t7.Contains("Process exited with code=7")) "P7 wrong exit output: $t7"
        Write-Host ("PASS P7_EXIT_BEFORE_OR_DURING_PAUSE exit={0}" -f $s7.Proc.ExitCode)
    } finally { Close-Dbg $s7 }

    # P8: Pause while already stopped + IDE Pause with no active target
    $s8 = Start-DbgPipe $tgtInstant
    try {
        Wait-DbgText $s8 "Paused before entry" | Out-Null
        Send-Dbg $s8 "pause`n"
        Wait-DbgText $s8 "Target is already paused" 2000 | Out-Null
        Send-Dbg $s8 "c`n"
        Assert-True ($s8.Proc.WaitForExit(4000)) "P8 did not exit"
        Write-Host "PASS P8_ALREADY_PAUSED_SAFE"
    } finally { Close-Dbg $s8 }

    # P9: IDE Pause (422) button E2E + UI responsiveness + Stop (407) still terminates
    $so9 = Join-Path $repoRoot "bin\_pause_p9.txt"
    $ide9 = Start-IdeDbg @("--dbg-target=$tgtBase", "--dbg-auto-close") $so9
    try {
        # First verify Pause with NO active target? Tested in P9b below; here test live Pause on running target!
        Wait-Ctrl $ide9.Hwnd 405 "Paused before entry" | Out-Null
        [void][PauseHarness]::Click($ide9.Hwnd, 419) # Cont -> target starts ticking
        Wait-Ctrl $ide9.Hwnd 405 "TICK_1" 4000 | Out-Null
        $swPing = [Diagnostics.Stopwatch]::StartNew()
        $pingOk = [PauseHarness]::Ping($ide9.Hwnd, 250)
        $swPing.Stop()
        Assert-True ($pingOk -and $swPing.ElapsedMilliseconds -lt 200) "P9 ping failed/slow"
        [void][PauseHarness]::Click($ide9.Hwnd, 422) # Pause button!
        [void][PauseHarness]::Click($ide9.Hwnd, 422) # Duplicate Pause click -> ignored cleanly
        Wait-Ctrl $ide9.Hwnd 412 "paused" 4000 | Out-Null
        Wait-Ctrl $ide9.Hwnd 405 "Paused by user request" 3000 | Out-Null
        [void][PauseHarness]::Click($ide9.Hwnd, 407) # Stop STILL terminates!
        Assert-True ($ide9.Proc.WaitForExit(5000)) "P9 IDE did not exit after Stop"
        $kv9 = Parse-LastKv $so9 "IDE_DBG_RESULT"
        Assert-True ([int64]$kv9["user_pauses"] -eq 1 -and $kv9["cancelled"] -eq "1" -and $kv9["h_open"] -eq $kv9["h_close"]) "P9 failed: $($kv9 | Out-String)"
        Write-Host ("PASS P9_IDE_PAUSE_AND_STOP ping_ms={0} user_pauses={1} pause_dups={2} cancelled={3} handles={4}/{5}" -f $swPing.ElapsedMilliseconds, $kv9["user_pauses"], $kv9["pause_dups"], $kv9["cancelled"], $kv9["h_open"], $kv9["h_close"])
    } finally {
        try { if (-not $ide9.Proc.HasExited) { $ide9.Proc.Kill() } } catch {}
        Remove-Item $so9, "$so9.err" -ErrorAction SilentlyContinue
    }

    # P9b: IDE Pause button with no active target
    $so9b = Join-Path $repoRoot "bin\_pause_p9b.txt"
    $ide9b = Start-IdeDbg @() $so9b
    try {
        [void][PauseHarness]::Click($ide9b.Hwnd, 422)
        Wait-Ctrl $ide9b.Hwnd 405 "no active target to pause" 3000 | Out-Null
        [void][PauseHarness]::Click($ide9b.Hwnd, 406)
        $ide9b.Proc.WaitForExit(3000) | Out-Null
        Write-Host "PASS P9B_IDE_PAUSE_NO_TARGET"
    } finally {
        try { if (-not $ide9b.Proc.HasExited) { $ide9b.Proc.Kill() } } catch {}
        Remove-Item $so9b, "$so9b.err" -ErrorAction SilentlyContinue
    }

    # P10: Partial pipe write, CRLF, malformed command, overlong command, EOF
    $s10 = Start-DbgPipe $tgtBase
    try {
        Wait-DbgText $s10 "Paused before entry" | Out-Null
        Send-Dbg $s10 "c`n"
        Wait-DbgText $s10 "TICK_1" | Out-Null
        # Malformed + overlong (600 chars) + partial CRLF pause
        Send-Dbg $s10 ("bogus_cmd`r`n")
        Wait-DbgText $s10 "invalid async command" 2000 | Out-Null
        Send-Dbg $s10 (("x" * 600) + "`n")
        Wait-DbgText $s10 "overlong async command ignored" 2000 | Out-Null
        Send-Dbg $s10 "pau"
        Start-Sleep -Milliseconds 120
        Send-Dbg $s10 "se`r`n"
        Wait-DbgText $s10 "Paused by user request" 3000 | Out-Null
        # Close stdin (EOF) while resuming -> debugger must NOT hang or spin!
        Send-Dbg $s10 "c`n"
        $s10.Proc.StandardInput.Close()
        Assert-True ($s10.Proc.WaitForExit(6000)) "P10 hung after EOF"
        [void]$s10.Reader.Join(1000)
        Write-Host ("PASS P10_PIPE_PARTIAL_CRLF_OVERLONG_EOF exit={0}" -f $s10.Proc.ExitCode)
    } finally { Close-Dbg $s10 }

    # P11: Standalone debugger REPL remains functional (real disk-file redirected stdin, FILE_TYPE_DISK=1)
    $p11File = Join-Path $repoRoot "bin\_p11_cmds.txt"
    "b 3`nc`nregs`nlocals`nbt`ns`nn`npause`nc`n" | Set-Content $p11File -Encoding ASCII -NoNewline
    $p11Out = cmd /c "`"$dbgExe`" `"$tgtBpAfter`" < `"$p11File`"" | Out-String
    $p11Rc = $LASTEXITCODE
    Remove-Item $p11File -ErrorAction SilentlyContinue
    Assert-True ($p11Rc -eq 42) "P11 exit=$p11Rc out=$p11Out"
    Assert-True ($p11Out.Contains("Hit breakpoint #1 at hit_me line 3") -and $p11Out.Contains("REGS RIP=") -and $p11Out.Contains("Target is already paused")) "P11 missing expected REPL output"
    Write-Host "PASS P11_STANDALONE_REPL exit=42"

    # P12: Repeated 4x start -> Pause (422) -> Cont (419) -> Stop (407) handle-leak test
    $so12 = Join-Path $repoRoot "bin\_pause_p12.txt"
    $ide12 = Start-IdeDbg @("--dbg-target=$tgtBase", "--dbg-repeat=4", "--dbg-auto-close") $so12
    try {
        for ($i = 1; $i -le 4; $i++) {
            Wait-Ctrl $ide12.Hwnd 405 "Paused before entry" 5000 | Out-Null
            Start-Sleep -Milliseconds 60
            [void][PauseHarness]::Click($ide12.Hwnd, 419) # Cont
            Wait-Ctrl $ide12.Hwnd 405 "TICK_0" 4000 | Out-Null
            [void][PauseHarness]::Click($ide12.Hwnd, 422) # Pause
            Wait-Ctrl $ide12.Hwnd 412 "paused" 4000 | Out-Null
            [void][PauseHarness]::Click($ide12.Hwnd, 407) # Stop session $i
            if ($i -lt 4) {
                Start-Sleep -Milliseconds 250
            }
        }
        Assert-True ($ide12.Proc.WaitForExit(6000)) "P12 IDE did not exit after 4 sessions"
        $kv12 = Parse-LastKv $so12 "IDE_DBG_RESULT"
        Assert-True ($kv12["sessions_done"] -eq "4" -and $kv12["h_open"] -eq $kv12["h_close"] -and [int64]$kv12["h_open"] -eq 36) "P12 failed: sessions=$($kv12["sessions_done"]) h=$($kv12["h_open"])/$($kv12["h_close"])"
        Write-Host ("PASS P12_REPEAT_4X_PAUSE_STOP sessions={0} handles={1}/{2}" -f $kv12["sessions_done"], $kv12["h_open"], $kv12["h_close"])
    } finally {
        try { if (-not $ide12.Proc.HasExited) { $ide12.Proc.Kill() } } catch {}
        Remove-Item $so12, "$so12.err" -ErrorAction SilentlyContinue
    }

    Write-Host "IDE_DBG_PAUSE_TESTS_RC=0"
    exit 0
} finally {
    Pop-Location
}
