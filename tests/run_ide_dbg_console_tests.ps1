# tests/run_ide_dbg_console_tests.ps1
# Real Windows Console (FILE_TYPE_CHAR, GetConsoleMode != 0) E2E suite for ECO-03 async Pause (C1-C12).
# Uses genuine Win32 conhost.exe (AllocConsole) + WriteConsoleInputA KEY_EVENT injection.
# ZERO fake pipes or disk-file redirection for console tests (C1-C10, C12).
# NOTE: Child helper script runs in its own conhost so the caller's console is never detached.

$ErrorActionPreference = "Stop"
$repoRoot = Split-Path -Parent $PSScriptRoot
$dbgExe = Join-Path $repoRoot "bin\qadav_dbg.exe"
$tgtLong = Join-Path $repoRoot "bin\_dbg_pause_tgt.exe"
$tgtInstant = Join-Path $repoRoot "bin\_dbg_pause_instant.exe"
$tgtBpAfter = Join-Path $repoRoot "bin\_dbg_pause_bpafter.exe"
$tgtStepSlp = Join-Path $repoRoot "bin\_dbg_pause_stepslp.exe"
$workerPs = Join-Path $repoRoot "bin\_con_worker.ps1"

function Assert-True([bool]$cond, [string]$msg) {
    if (-not $cond) { throw "ASSERT FAIL: $msg" }
}

function Build-ModeTarget([string]$mode, [string]$outExe) {
    $src = Join-Path $repoRoot "bin\_ct_$mode.ydv"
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

# Child script runs inside its OWN AllocConsole() conhost so stdin is genuine FILE_TYPE_CHAR (2)
@'
param([string]$CaseName, [string]$DbgExe, [string]$TgtLong, [string]$TgtInstant, [string]$TgtBpAfter, [string]$TgtStepSlp, [string]$ResultFile)
$ErrorActionPreference = "Stop"

Add-Type -TypeDefinition @"
using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using System.Threading;

public static class RealCon {
    [StructLayout(LayoutKind.Explicit, Size = 20)]
    public struct INPUT_RECORD {
        [FieldOffset(0)] public ushort EventType;
        [FieldOffset(4)] public int bKeyDown;
        [FieldOffset(8)] public ushort wRepeatCount;
        [FieldOffset(10)] public ushort wVirtualKeyCode;
        [FieldOffset(12)] public ushort wVirtualScanCode;
        [FieldOffset(14)] public byte AsciiChar;
        [FieldOffset(16)] public uint dwControlKeyState;
    }

    [DllImport("kernel32.dll")] public static extern bool FreeConsole();
    [DllImport("kernel32.dll")] public static extern bool AllocConsole();
    [DllImport("kernel32.dll")] public static extern IntPtr GetStdHandle(int nStdHandle);
    [DllImport("kernel32.dll")] public static extern uint GetFileType(IntPtr h);
    [DllImport("kernel32.dll")] public static extern bool GetConsoleMode(IntPtr h, out uint mode);
    [DllImport("kernel32.dll")] public static extern bool FlushConsoleInputBuffer(IntPtr h);
    [DllImport("kernel32.dll", CharSet = CharSet.Ansi)] public static extern bool WriteConsoleInputA(IntPtr h, INPUT_RECORD[] recs, uint len, out uint written);

    public static void SendKey(IntPtr hIn, ushort vk, byte ch, uint ctrlState = 0) {
        var arr = new INPUT_RECORD[2];
        arr[0].EventType = 1; arr[0].bKeyDown = 1; arr[0].wRepeatCount = 1; arr[0].wVirtualKeyCode = vk; arr[0].AsciiChar = ch; arr[0].dwControlKeyState = ctrlState;
        arr[1].EventType = 1; arr[1].bKeyDown = 0; arr[1].wRepeatCount = 1; arr[1].wVirtualKeyCode = vk; arr[1].AsciiChar = ch; arr[1].dwControlKeyState = ctrlState;
        uint w;
        WriteConsoleInputA(hIn, arr, 2, out w);
    }

    public static void SendNonKeyNoise(IntPtr hIn) {
        var arr = new INPUT_RECORD[2];
        arr[0].EventType = 16; // FOCUS_EVENT
        arr[1].EventType = 2;  // MOUSE_EVENT
        uint w;
        WriteConsoleInputA(hIn, arr, 2, out w);
    }

    public static void SendText(IntPtr hIn, string s) {
        foreach (char c in s) {
            ushort vk = 0;
            if (c == '\r') vk = 0x0D;
            else if (c == '\n') vk = 0x0A;
            else if (c == '\b') vk = 0x08;
            SendKey(hIn, vk, (byte)c, 0);
        }
    }

    public static Thread StartReader(StreamReader reader, StringBuilder sb, object sync) {
        var t = new Thread(() => {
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

[void][RealCon]::FreeConsole()
if (-not [RealCon]::AllocConsole()) { throw "AllocConsole failed" }
$hIn = [RealCon]::GetStdHandle(-10)
$ft = [RealCon]::GetFileType($hIn)
[uint32]$cm = 0
$gcmOk = [RealCon]::GetConsoleMode($hIn, [ref]$cm)
if ($ft -ne 2 -or -not $gcmOk) { throw "Expected real FILE_TYPE_CHAR console (ft=$ft gcm=$gcmOk)" }

function Start-ConDbg([string]$target) {
    [void][RealCon]::FlushConsoleInputBuffer($hIn)
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $DbgExe
    $psi.Arguments = "`"$target`""
    $psi.UseShellExecute = $false
    $psi.RedirectStandardInput = $false   # CRITICAL: inherit genuine conhost FILE_TYPE_CHAR stdin!
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.CreateNoWindow = $false
    $p = New-Object System.Diagnostics.Process
    $p.StartInfo = $psi
    $sb = New-Object System.Text.StringBuilder
    $sync = New-Object object
    if (-not $p.Start()) { throw "Failed starting qadav_dbg" }
    [void]$p.Handle
    $rd = [RealCon]::StartReader($p.StandardOutput, $sb, $sync)
    return @{ Proc = $p; Buf = $sb; Sync = $sync; Reader = $rd }
}

function Get-Txt($s) {
    [System.Threading.Monitor]::Enter($s.Sync)
    try { return $s.Buf.ToString() } finally { [System.Threading.Monitor]::Exit($s.Sync) }
}

function Wait-Txt($s, [string]$sub, [int]$ms = 6000) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.ElapsedMilliseconds -lt $ms) {
        $t = Get-Txt $s
        if ($t.Contains($sub)) { return $t }
        Start-Sleep -Milliseconds 20
    }
    throw "[$CaseName] Timeout waiting for '$sub'. Out=$(Get-Txt $s)"
}

function End-ConDbg($s) {
    try { if (-not $s.Proc.HasExited) { $s.Proc.Kill(); $s.Proc.WaitForExit(2000) | Out-Null } } catch {}
    try { [void]$s.Reader.Join(1000) } catch {}
    try { $s.Proc.Dispose() } catch {}
}

$summary = ""
try {
    switch ($CaseName) {
        "C1_C2" {
            $s = Start-ConDbg $TgtLong
            try {
                Wait-Txt $s "Console async pause enabled (FILE_TYPE_CHAR)" | Out-Null
                Wait-Txt $s "Paused before entry" | Out-Null
                [RealCon]::SendText($hIn, "c`r")
                Wait-Txt $s "TICK_1" | Out-Null
                [RealCon]::SendNonKeyNoise($hIn)
                $swP = [Diagnostics.Stopwatch]::StartNew()
                [RealCon]::SendText($hIn, "pause`r`n")
                Wait-Txt $s "Paused by user request" 3000 | Out-Null
                $swP.Stop()
                $t0 = Get-Txt $s
                $tb = ([regex]::Matches($t0, "TICK_")).Count
                Start-Sleep -Milliseconds 500
                $ta = ([regex]::Matches((Get-Txt $s), "TICK_")).Count
                if ($ta -ne $tb -or $tb -ge 18) { throw "C1 did not freeze! $tb -> $ta" }
                [RealCon]::SendText($hIn, "c`r")
                if (-not $s.Proc.WaitForExit(6000)) { throw "C2 did not exit" }
                [void]$s.Reader.Join(1000)
                $te = Get-Txt $s
                $pc = ([regex]::Matches($te, "Paused by user request")).Count
                if (-not $te.Contains("DONE_LONG") -or $s.Proc.ExitCode -ne 42 -or $pc -ne 1) { throw "C2 failed exit=$($s.Proc.ExitCode) pauses=$pc" }
                $summary = "PASS C1_C2 ft=$ft gcm=$gcmOk pause_ms=$($swP.ElapsedMilliseconds) ticks_frozen=$tb/$ta pauses=$pc exit=$($s.Proc.ExitCode)"
            } finally { End-ConDbg $s }
        }
        "C3" {
            $s = Start-ConDbg $TgtBpAfter
            try {
                Wait-Txt $s "Console async pause enabled (FILE_TYPE_CHAR)" | Out-Null
                Wait-Txt $s "Paused before entry" | Out-Null
                [RealCon]::SendText($hIn, "b 3`r")
                Wait-Txt $s "Breakpoint #1 set at line 3" | Out-Null
                [RealCon]::SendText($hIn, "c`r")
                Wait-Txt $s "BEFORE_SLEEP" | Out-Null
                [RealCon]::SendText($hIn, "pause`r")
                Wait-Txt $s "Paused by user request" 3000 | Out-Null
                [RealCon]::SendText($hIn, "bl`r")
                Wait-Txt $s "#1 line 3" 2000 | Out-Null
                [RealCon]::SendText($hIn, "c`r")
                Wait-Txt $s "Hit breakpoint #1 at hit_me line 3" 3000 | Out-Null
                [RealCon]::SendText($hIn, "c`r")
                if (-not $s.Proc.WaitForExit(4000) -or $s.Proc.ExitCode -ne 42) { throw "C3 failed exit=$($s.Proc.ExitCode)" }
                $summary = "PASS C3_CON_BP_PRESERVED ft=$ft bp_intact=1 exit=42"
            } finally { End-ConDbg $s }
        }
        "C4" {
            $s = Start-ConDbg $TgtStepSlp
            try {
                Wait-Txt $s "Console async pause enabled (FILE_TYPE_CHAR)" | Out-Null
                Wait-Txt $s "Paused before entry" | Out-Null
                [RealCon]::SendText($hIn, "b 10`r")
                Wait-Txt $s "Breakpoint #1 set at line 10" | Out-Null
                [RealCon]::SendText($hIn, "c`r")
                Wait-Txt $s "Hit breakpoint #1 at main line 10" | Out-Null
                [RealCon]::SendText($hIn, "n`r")
                Wait-Txt $s "SLOW_WORK_IN" 3000 | Out-Null
                [RealCon]::SendText($hIn, "pause`r")
                Wait-Txt $s "Paused by user request" 3000 | Out-Null
                [RealCon]::SendText($hIn, "c`r")
                if (-not $s.Proc.WaitForExit(4000) -or $s.Proc.ExitCode -ne 42) { throw "C4 failed exit=$($s.Proc.ExitCode)" }
                $summary = "PASS C4_CON_PAUSE_DURING_STEP_OVER ft=$ft exit=42"
            } finally { End-ConDbg $s }
        }
        "C5" {
            $s = Start-ConDbg $TgtLong
            try {
                Wait-Txt $s "Console async pause enabled (FILE_TYPE_CHAR)" | Out-Null
                Wait-Txt $s "Paused before entry" | Out-Null
                [RealCon]::SendText($hIn, "c`r")
                Wait-Txt $s "TICK_1" | Out-Null
                [RealCon]::SendText($hIn, "pause`rpause`r")
                Wait-Txt $s "Paused by user request" 3000 | Out-Null
                Start-Sleep -Milliseconds 150
                $pc = ([regex]::Matches((Get-Txt $s), "Paused by user request")).Count
                if ($pc -ne 1) { throw "C5 expected 1 pause, got $pc" }
                [RealCon]::SendText($hIn, "c`r")
                if (-not $s.Proc.WaitForExit(6000) -or $s.Proc.ExitCode -ne 42) { throw "C5 failed" }
                $summary = "PASS C5_CON_REPEATED_PAUSE ft=$ft pauses=$pc exit=42"
            } finally { End-ConDbg $s }
        }
        "C6" {
            $s = Start-ConDbg $TgtInstant
            try {
                Wait-Txt $s "Console async pause enabled (FILE_TYPE_CHAR)" | Out-Null
                Wait-Txt $s "Paused before entry" | Out-Null
                [RealCon]::SendText($hIn, "c`r")
                [RealCon]::SendText($hIn, "pause`r")
                if (-not $s.Proc.WaitForExit(4000) -or $s.Proc.ExitCode -ne 7) { throw "C6 failed exit=$($s.Proc.ExitCode)" }
                $summary = "PASS C6_CON_EXIT_DURING_PAUSE ft=$ft exit=7"
            } finally { End-ConDbg $s }
        }
        "C7" {
            $s = Start-ConDbg $TgtInstant
            try {
                Wait-Txt $s "Console async pause enabled (FILE_TYPE_CHAR)" | Out-Null
                Wait-Txt $s "Paused before entry" | Out-Null
                [RealCon]::SendText($hIn, "pause`r")
                Wait-Txt $s "Target is already paused" 2000 | Out-Null
                [RealCon]::SendText($hIn, "c`r")
                if (-not $s.Proc.WaitForExit(4000) -or $s.Proc.ExitCode -ne 7) { throw "C7 failed" }
                $summary = "PASS C7_CON_ALREADY_PAUSED ft=$ft exit=7"
            } finally { End-ConDbg $s }
        }
        "C8" {
            $s = Start-ConDbg $TgtLong
            try {
                Wait-Txt $s "Console async pause enabled (FILE_TYPE_CHAR)" | Out-Null
                Wait-Txt $s "Paused before entry" | Out-Null
                [RealCon]::SendText($hIn, "c`r")
                Wait-Txt $s "TICK_1" | Out-Null
                # Ctrl-C (AsciiChar=3)
                [RealCon]::SendKey($hIn, 0x43, 3, 0x08)
                Wait-Txt $s "Paused by user request" 3000 | Out-Null
                [RealCon]::SendText($hIn, "c`r")
                Start-Sleep -Milliseconds 150
                # Ctrl-Break (VK_CANCEL=3)
                [RealCon]::SendKey($hIn, 3, 0, 0x08)
                $swB = [Diagnostics.Stopwatch]::StartNew()
                $pc = 0
                while ($swB.ElapsedMilliseconds -lt 3000) {
                    $pc = ([regex]::Matches((Get-Txt $s), "Paused by user request")).Count
                    if ($pc -ge 2) { break }
                    Start-Sleep -Milliseconds 25
                }
                if ($pc -ne 2) { throw "C8 expected 2 pauses (Ctrl-C + Ctrl-Break), got $pc. Out=$(Get-Txt $s)" }
                [RealCon]::SendText($hIn, "c`r")
                if (-not $s.Proc.WaitForExit(6000) -or $s.Proc.ExitCode -ne 42) { throw "C8 failed exit=$($s.Proc.ExitCode)" }
                $summary = "PASS C8_CON_CTRLC_CTRLBREAK ft=$ft pauses=$pc exit=42"
            } finally { End-ConDbg $s }
        }
        "C9" {
            $s = Start-ConDbg $TgtLong
            try {
                Wait-Txt $s "Console async pause enabled (FILE_TYPE_CHAR)" | Out-Null
                Wait-Txt $s "Paused before entry" | Out-Null
                [RealCon]::SendText($hIn, "c`r")
                Wait-Txt $s "TICK_1" | Out-Null
                [RealCon]::SendText($hIn, "bogus`r`n")
                Wait-Txt $s "invalid async command" 2000 | Out-Null
                [RealCon]::SendText($hIn, (("x" * 560) + "`r`n"))
                Wait-Txt $s "overlong async command ignored" 3000 | Out-Null
                # Partial + Backspace + CRLF
                [RealCon]::SendText($hIn, "paux`b")
                Start-Sleep -Milliseconds 100
                [RealCon]::SendText($hIn, "se`r`n")
                Wait-Txt $s "Paused by user request" 3000 | Out-Null
                [RealCon]::SendText($hIn, "c`r")
                if (-not $s.Proc.WaitForExit(6000) -or $s.Proc.ExitCode -ne 42) { throw "C9 failed exit=$($s.Proc.ExitCode)" }
                $summary = "PASS C9_CON_BS_CRLF_BAD_OVERLONG ft=$ft exit=42"
            } finally { End-ConDbg $s }
        }
        "C10" {
            # Warm up 1 session to settle .NET threadpool/ETW handles, then measure 4 repeated sessions cleanly
            $hStart = 0
            for ($i = 0; $i -le 4; $i++) {
                if ($i -eq 1) {
                    [GC]::Collect(); [GC]::WaitForPendingFinalizers()
                    $hStart = (Get-Process -Id $PID).HandleCount
                }
                $s = Start-ConDbg $TgtLong
                try {
                    Wait-Txt $s "Console async pause enabled (FILE_TYPE_CHAR)" | Out-Null
                    Wait-Txt $s "Paused before entry" | Out-Null
                    [RealCon]::SendText($hIn, "c`r")
                    Wait-Txt $s "TICK_0" | Out-Null
                    [RealCon]::SendText($hIn, "pause`r")
                    Wait-Txt $s "Paused by user request" 3000 | Out-Null
                    [RealCon]::SendText($hIn, "q`r")
                    if (-not $s.Proc.WaitForExit(4000)) { throw "C10 iter $i hung" }
                } finally { End-ConDbg $s }
            }
            [GC]::Collect(); [GC]::WaitForPendingFinalizers()
            $hEnd = (Get-Process -Id $PID).HandleCount
            $delta = $hEnd - $hStart
            if ([Math]::Abs($delta) -gt 8) { throw "C10 handle drift too large: $hStart -> $hEnd (delta=$delta)" }
            $summary = "PASS C10_CON_REPEAT_4X ft=$ft handles_before=$hStart handles_after=$hEnd delta=$delta"
        }
        "C12" {
            # Real interactive console (FILE_TYPE_CHAR) stopped REPL verification!
            $s = Start-ConDbg $TgtBpAfter
            try {
                Wait-Txt $s "Console async pause enabled (FILE_TYPE_CHAR)" | Out-Null
                Wait-Txt $s "Paused before entry" | Out-Null
                [RealCon]::SendText($hIn, "b 3`r")
                Wait-Txt $s "Breakpoint #1 set at line 3" | Out-Null
                [RealCon]::SendText($hIn, "c`r")
                Wait-Txt $s "Hit breakpoint #1 at hit_me line 3" 3000 | Out-Null
                [RealCon]::SendText($hIn, "regs`r")
                Wait-Txt $s "REGS RIP=" 2000 | Out-Null
                [RealCon]::SendText($hIn, "locals`r")
                Wait-Txt $s "v = 42" 2000 | Out-Null
                [RealCon]::SendText($hIn, "bt`r")
                Wait-Txt $s "#0 hit_me" 2000 | Out-Null
                [RealCon]::SendText($hIn, "s`r")
                Wait-Txt $s "Stopped in hit_me line 4" 2000 | Out-Null
                [RealCon]::SendText($hIn, "n`r")
                Wait-Txt $s "Stopped in main line" 2000 | Out-Null
                [RealCon]::SendText($hIn, "pause`r")
                Wait-Txt $s "Target is already paused" 2000 | Out-Null
                [RealCon]::SendText($hIn, "c`r")
                if (-not $s.Proc.WaitForExit(4000) -or $s.Proc.ExitCode -ne 42) { throw "C12 failed exit=$($s.Proc.ExitCode)" }
                $summary = "PASS C12_CON_STOPPED_REPL ft=$ft exit=42"
            } finally { End-ConDbg $s }
        }
        default { throw "Unknown case $CaseName" }
    }
    Set-Content -Path $ResultFile -Value $summary -Encoding ASCII
    exit 0
} catch {
    Set-Content -Path $ResultFile -Value ("FAIL " + $CaseName + ": " + $_.Exception.Message) -Encoding ASCII
    exit 1
}
'@ | Set-Content $workerPs -Encoding ASCII

Push-Location $repoRoot
try {
    Build-ModeTarget "long" $tgtLong
    Build-ModeTarget "instant" $tgtInstant
    Build-ModeTarget "bpafter" $tgtBpAfter
    Build-ModeTarget "stepslp" $tgtStepSlp

    $cases = @("C1_C2", "C3", "C4", "C5", "C6", "C7", "C8", "C9", "C10", "C12")
    foreach ($c in $cases) {
        $rf = Join-Path $repoRoot "bin\_con_res_$c.txt"
        Remove-Item $rf -ErrorAction SilentlyContinue
        $wp = Start-Process -FilePath "powershell.exe" -ArgumentList @("-NoProfile", "-ExecutionPolicy", "Bypass", "-File", $workerPs, "-CaseName", $c, "-DbgExe", $dbgExe, "-TgtLong", $tgtLong, "-TgtInstant", $tgtInstant, "-TgtBpAfter", $tgtBpAfter, "-TgtStepSlp", $tgtStepSlp, "-ResultFile", $rf) -WindowStyle Hidden -PassThru
        [void]$wp.Handle
        if (-not $wp.WaitForExit(25000)) {
            $wp.Kill(); $wp.WaitForExit(2000) | Out-Null
            throw "TIMEOUT in console case $c"
        }
        $wp.WaitForExit(); $wp.Refresh()
        $msg = if (Test-Path $rf) { (Get-Content $rf -Raw).Trim() } else { "NO_RESULT_FILE exit=$($wp.ExitCode)" }
        Remove-Item $rf -ErrorAction SilentlyContinue
        Write-Host $msg
        if ($wp.ExitCode -ne 0) { throw "Console case $c failed: $msg" }
    }

    Write-Host "IDE_DBG_CONSOLE_TESTS_RC=0"
    exit 0
} finally {
    Remove-Item $workerPs -ErrorAction SilentlyContinue
    Pop-Location
}
