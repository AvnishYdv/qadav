# tests/run_ide_qpk_sec_lock_tests.ps1
# Deterministic E2E verification for ECO-03 Tasks A, B, and C:
#   A1-A7: --token-stdin secure delivery (absent from command line, auth ok/fail, zeroization, legacy --token warning)
#   B1-B7: Windows OS LockFileEx (.qpk\.qpk.oslock) cross-process locking, wait/timeout, forced kill release,
#          invalid lock path, rollback/recover, and non-blocking read-only commands
#   C1-C4: clean vs cache clean scope transparency, cancel confirmation, source & manifest preservation

$ErrorActionPreference = "Stop"

Add-Type -TypeDefinition @"
using System;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;

public static class QpkSecLockHarness {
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
    [DllImport("kernel32.dll", SetLastError = true, CharSet = CharSet.Ansi)]
    public static extern IntPtr CreateFileA(string name, uint access, uint share, IntPtr sa, uint disp, uint flags, IntPtr tmpl);
    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern bool LockFileEx(IntPtr h, uint flags, uint res, uint nLow, uint nHigh, ref System.Threading.NativeOverlapped ov);
    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern bool UnlockFileEx(IntPtr h, uint res, uint nLow, uint nHigh, ref System.Threading.NativeOverlapped ov);
    [DllImport("kernel32.dll", SetLastError = true)]
    public static extern bool CloseHandle(IntPtr h);

    public static bool TryAcquireAndRelease(string path) {
        IntPtr h = CreateFileA(path, 0xC0000000u, 3u, IntPtr.Zero, 4u, 128u, IntPtr.Zero);
        if (h == new IntPtr(-1) || h == IntPtr.Zero) return false;
        var ov = new System.Threading.NativeOverlapped();
        bool ok = LockFileEx(h, 3u, 0u, 1u, 0u, ref ov);
        if (ok) UnlockFileEx(h, 0u, 1u, 0u, ref ov);
        CloseHandle(h);
        return ok;
    }

    public static IntPtr FindDialogByTitle(uint targetPid, string titleSub) {
        IntPtr found = IntPtr.Zero;
        EnumWindows((h, lp) => {
            uint pid; GetWindowThreadProcessId(h, out pid);
            if (pid == targetPid && IsWindowVisible(h)) {
                var cb = new StringBuilder(64); GetClassNameW(h, cb, 64);
                var sb = new StringBuilder(256); GetWindowTextW(h, sb, 256);
                if (cb.ToString() == "#32770" && sb.ToString().Contains(titleSub)) {
                    found = h; return false;
                }
            }
            return true;
        }, IntPtr.Zero);
        return found;
    }

    public static string ReadCtrl(IntPtr hDlg, int id) {
        IntPtr hc = GetDlgItem(hDlg, id);
        if (hc == IntPtr.Zero) return "";
        var sb = new StringBuilder(65536); IntPtr res;
        IntPtr ok = SendMessageTimeoutA(hc, 0x000D, new IntPtr(sb.Capacity), sb, 0x0002, 250, out res);
        return (ok == IntPtr.Zero) ? "<TIMEOUT>" : sb.ToString();
    }
    public static void SetCtrl(IntPtr hDlg, int id, string txt) {
        IntPtr hc = GetDlgItem(hDlg, id);
        if (hc != IntPtr.Zero) SendMessageA(hc, 0x000C, IntPtr.Zero, txt);
    }
    public static bool Click(IntPtr hDlg, int id) {
        IntPtr hc = GetDlgItem(hDlg, id);
        return (hc != IntPtr.Zero) && PostMessageA(hc, 0x00F5, IntPtr.Zero, IntPtr.Zero);
    }
}
"@

$repoRoot = Split-Path -Parent $PSScriptRoot
$qpkExe = Join-Path $repoRoot "bin\qpk.exe"
$ideExe = Join-Path $repoRoot "bin\qadav_ide.exe"
$ws = Join-Path $repoRoot "bin\_qpk_sl_ws"
$so = Join-Path $repoRoot "bin\_qpk_sl_ide.out"
$se = Join-Path $repoRoot "bin\_qpk_sl_ide.err"
$tokGood = "StdinSecTok_77788"
$tokBad = "WrongTok_99911"
$tokLeg = "LegacyTok_11122"
$seenUi = New-Object System.Collections.Generic.List[string]
$seenLogs = New-Object System.Collections.Generic.List[string]

function Assert-True([bool]$cond, [string]$msg) {
    if (-not $cond) { throw "ASSERT FAIL: $msg" }
}

function Run-Qpk([string]$cwd, [string[]]$qargs, [string]$stdinText = $null) {
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $qpkExe
    $psi.Arguments = ($qargs | ForEach-Object { if ($_ -match '\s') { '"' + $_ + '"' } else { $_ } }) -join ' '
    $psi.WorkingDirectory = $cwd
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.RedirectStandardInput = ($null -ne $stdinText)
    $psi.CreateNoWindow = $true
    $p = New-Object System.Diagnostics.Process
    $p.StartInfo = $psi
    [void]$p.Start()
    [void]$p.Handle
    if ($null -ne $stdinText) {
        $p.StandardInput.Write($stdinText)
        $p.StandardInput.Close()
    }
    $out = $p.StandardOutput.ReadToEnd()
    $err = $p.StandardError.ReadToEnd()
    $p.WaitForExit()
    $p.Refresh()
    $rc = $p.ExitCode
    $p.Dispose()
    [void]$seenLogs.Add("$out`n$err")
    return @{ Rc = $rc; Out = $out; Err = $err }
}

function Wait-Ctrl([IntPtr]$h, [int]$id, [string]$sub, [int]$ms = 8000) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.ElapsedMilliseconds -lt $ms) {
        $t = [QpkSecLockHarness]::ReadCtrl($h, $id)
        if ($id -eq 405 -and $t -ne "" -and $t -ne "<TIMEOUT>") { [void]$seenUi.Add($t) }
        if ($t.Contains($sub)) { return $t }
        Start-Sleep -Milliseconds 30
    }
    throw "Timeout waiting ctrl $id for '$sub' (last='$([QpkSecLockHarness]::ReadCtrl($h, $id))')"
}

function Answer-Confirm([uint32]$idePid, [string]$titleSub, [bool]$yes) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.ElapsedMilliseconds -lt 5000) {
        $md = [QpkSecLockHarness]::FindDialogByTitle($idePid, $titleSub)
        if ($md -ne [IntPtr]::Zero) {
            $btn = if ($yes) { 6 } else { 7 }
            Assert-True ([QpkSecLockHarness]::Click($md, $btn)) "Failed clicking confirm btn=$btn"
            Start-Sleep -Milliseconds 40
            return
        }
        Start-Sleep -Milliseconds 25
    }
    throw "Confirm dialog '$titleSub' did not appear"
}

function Parse-TagKv([string]$soFile, [string]$tag) {
    $raw = if (Test-Path $soFile) { Get-Content $soFile -Raw } else { "" }
    $flat = ($raw -replace "`r?`n", " ") -replace '\s+', ' '
    $idx = $flat.LastIndexOf($tag)
    Assert-True ($idx -ge 0) "Missing $tag in $flat"
    $tail = $flat.Substring($idx + $tag.Length)
    $ni = $tail.IndexOf("IDE_")
    if ($ni -ge 0) { $tail = $tail.Substring(0, $ni) }
    $m = @{}
    foreach ($tok in ($tail.Trim() -split '\s+')) {
        if ($tok -match '^([a-zA-Z0-9_]+)=(.+)$') { $m[$matches[1]] = $matches[2] }
    }
    return $m
}

function Start-LockHolder([string]$lockPath, [int]$holdMs, [string]$readyFlag) {
    Remove-Item $readyFlag -ErrorAction SilentlyContinue
    $code = @"
`$ErrorActionPreference = 'Stop'
Add-Type -TypeDefinition '
using System; using System.Runtime.InteropServices;
public static class LH {
  [DllImport("kernel32.dll", SetLastError=true, CharSet=CharSet.Ansi)]
  public static extern IntPtr CreateFileA(string n, uint a, uint s, IntPtr sa, uint d, uint f, IntPtr t);
  [DllImport("kernel32.dll", SetLastError=true)]
  public static extern bool LockFileEx(IntPtr h, uint fl, uint r, uint lo, uint hi, ref System.Threading.NativeOverlapped ov);
  [DllImport("kernel32.dll", SetLastError=true)]
  public static extern bool UnlockFileEx(IntPtr h, uint r, uint lo, uint hi, ref System.Threading.NativeOverlapped ov);
  [DllImport("kernel32.dll", SetLastError=true)]
  public static extern bool CloseHandle(IntPtr h);
  public static IntPtr OpenAndLock(string path) {
    IntPtr h = CreateFileA(path, 0xC0000000u, 3u, IntPtr.Zero, 4u, 128u, IntPtr.Zero);
    if (h == new IntPtr(-1) || h == IntPtr.Zero) return IntPtr.Zero;
    var ov = new System.Threading.NativeOverlapped();
    if (!LockFileEx(h, 3u, 0u, 1u, 0u, ref ov)) { CloseHandle(h); return IntPtr.Zero; }
    return h;
  }
  public static void UnlockAndClose(IntPtr h) {
    var ov = new System.Threading.NativeOverlapped();
    UnlockFileEx(h, 0u, 1u, 0u, ref ov);
    CloseHandle(h);
  }
}'
`$h = [LH]::OpenAndLock('$lockPath')
if (`$h -eq [IntPtr]::Zero) { exit 2 }
'HELD' | Set-Content -Path '$readyFlag' -NoNewline
Start-Sleep -Milliseconds $holdMs
[LH]::UnlockAndClose(`$h)
exit 0
"@
    $enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($code))
    $p = Start-Process -FilePath "powershell.exe" -ArgumentList @("-NoProfile", "-EncodedCommand", $enc) -WindowStyle Hidden -PassThru
    [void]$p.Handle
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.ElapsedMilliseconds -lt 5000 -and -not (Test-Path $readyFlag) -and -not $p.HasExited) {
        Start-Sleep -Milliseconds 20
    }
    Assert-True (Test-Path $readyFlag) "Lock holder failed to acquire lock (exited=$($p.HasExited))"
    return $p
}

$ide = $null
$holder = $null
Push-Location $repoRoot
try {
    Remove-Item $ws, $so, $se -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Path $ws -Force | Out-Null

    # Setup workspace via CLI
    $rInit = Run-Qpk $ws @("init", "sl_demo")
    Assert-True ($rInit.Rc -eq 0) "init failed: $($rInit.Out) $($rInit.Err)"
    Assert-True ((Run-Qpk $ws @("registry", "init")).Rc -eq 0) "registry init failed"
    Assert-True ((Run-Qpk $ws @("keygen", "pub1")).Rc -eq 0) "keygen failed"
    Assert-True ((Run-Qpk $ws @("lock")).Rc -eq 0) "initial lock failed"

    # A7: help documents --token-stdin, legacy --token, lockfile vs oslock, clean vs cache clean
    $rHelp = Run-Qpk $ws @("--help")
    Assert-True ($rHelp.Rc -eq 0) "--help failed rc=$($rHelp.Rc)"
    Assert-True ($rHelp.Out.Contains("--token-stdin")) "help missing --token-stdin"
    Assert-True ($rHelp.Out.Contains("LEGACY/INSECURE")) "help missing LEGACY/INSECURE"
    Assert-True ($rHelp.Out.Contains(".qpk\.qpk.oslock")) "help missing oslock"
    Assert-True ($rHelp.Out.Contains("Deletes qadav.lock ONLY")) "help missing clean scope"
    Assert-True ($rHelp.Out.Contains("Removes .qpk\cache entries ONLY")) "help missing cache clean scope"

    # Launch IDE for A1-A6 and C3 tests
    $ide = Start-Process -FilePath $ideExe -ArgumentList @("--qpk-dir=$ws", "--qpk-emit-summary") -WorkingDirectory $repoRoot -WindowStyle Hidden -RedirectStandardOutput $so -RedirectStandardError $se -PassThru
    [void]$ide.Handle
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $hwnd = [IntPtr]::Zero
    while ($sw.ElapsedMilliseconds -lt 6000 -and $hwnd -eq [IntPtr]::Zero) {
        Start-Sleep -Milliseconds 25
        $hwnd = [QpkSecLockHarness]::FindDialogByTitle([uint32]$ide.Id, "Qadav Desktop IDE")
    }
    Assert-True ($hwnd -ne [IntPtr]::Zero) "IDE did not open"
    $idePid = [uint32]$ide.Id

    # A1: Start serve via IDE with token -> inspect Win32_Process.CommandLine!
    [QpkSecLockHarness]::SetCtrl($hwnd, 451, "0")
    [QpkSecLockHarness]::SetCtrl($hwnd, 452, $tokGood)
    [void][QpkSecLockHarness]::Click($hwnd, 463) # Serve
    $srvLbl = Wait-Ctrl $hwnd 465 "running http://127.0.0.1:" 8000
    Assert-True ($srvLbl -match 'http://127\.0\.0\.1:(\d+)') "Missing port in $srvLbl"
    $srvUrl = "http://127.0.0.1:$($matches[1])"

    $srvProc = @(Get-CimInstance Win32_Process -Filter "Name='qpk.exe' AND ParentProcessId=$idePid")
    Assert-True ($srvProc.Count -eq 1) "Expected 1 qpk.exe serve child, got $($srvProc.Count)"
    $cmdLine = [string]$srvProc[0].CommandLine
    Assert-True ($cmdLine.Contains("--token-stdin")) "Expected --token-stdin in cmdline: $cmdLine"
    Assert-True (-not $cmdLine.Contains("--token ")) "SECURITY FAIL: legacy --token in IDE cmdline: $cmdLine"
    Assert-True (-not $cmdLine.Contains($tokGood)) "SECURITY FAIL: token exposed in Win32_Process.CommandLine!"
    Write-Host "PASS A1_TOKEN_ABSENT_FROM_PROCESS_CMDLINE"

    # A2: IDE remote publish using --token-stdin succeeds!
    [QpkSecLockHarness]::SetCtrl($hwnd, 450, "pub1")
    [QpkSecLockHarness]::SetCtrl($hwnd, 451, $srvUrl)
    [QpkSecLockHarness]::SetCtrl($hwnd, 452, $tokGood)
    [void][QpkSecLockHarness]::Click($hwnd, 457)
    Wait-Ctrl $hwnd 405 "Published remotely sl_demo@0.1.0" | Out-Null
    Wait-Ctrl $hwnd 444 "ok (rc=0)" | Out-Null
    Write-Host "PASS A2_IDE_SECURE_STDIN_PUBLISH_OK"

    # A3: CLI authenticated publish via --token-stdin + health check
    $health = (Invoke-WebRequest -Uri "$srvUrl/v1/health" -UseBasicParsing -TimeoutSec 2).Content
    Assert-True ($health.Contains('"ok":true')) "Health failed: $health"
    "name = `"sl_demo`"`nversion = `"0.2.0`"`nentry = `"src/main.ydv`"`n" | Set-Content (Join-Path $ws "qadav.pkg") -Encoding ASCII
    $rCliPub = Run-Qpk $ws @("publish", "--sign", "pub1", "--remote", $srvUrl, "--token-stdin") "$tokGood`n"
    Assert-True ($rCliPub.Rc -eq 0 -and $rCliPub.Out.Contains("Published remotely")) "CLI stdin publish failed: $($rCliPub.Rc) $($rCliPub.Out) $($rCliPub.Err)"
    Assert-True ($rCliPub.Err.Contains("Token buffer zeroized (verified=1)")) "Missing zeroize verification on CLI publish"
    Write-Host "PASS A3_SERVE_AUTH_AND_CLI_STDIN_PUBLISH_OK"

    # A4: Wrong token + empty/malformed/oversized/conflicting/misplaced --token-stdin rejected
    [QpkSecLockHarness]::SetCtrl($hwnd, 452, $tokBad)
    [void][QpkSecLockHarness]::Click($hwnd, 457)
    Wait-Ctrl $hwnd 405 "status=401" | Out-Null
    Wait-Ctrl $hwnd 444 "failed (rc=7)" | Out-Null
    $rBad = Run-Qpk $ws @("publish", "--remote", $srvUrl, "--token-stdin") "$tokBad`n"
    Assert-True ($rBad.Rc -eq 7 -and $rBad.Out.Contains("status=401")) "Wrong token not rejected: $($rBad.Rc)"
    $rEmpty = Run-Qpk $ws @("publish", "--remote", $srvUrl, "--token-stdin") "`n"
    Assert-True ($rEmpty.Rc -eq 4) "Empty stdin token expected rc=4, got $($rEmpty.Rc)"
    $rQuote = Run-Qpk $ws @("publish", "--remote", $srvUrl, "--token-stdin") "bad`"tok`n"
    Assert-True ($rQuote.Rc -eq 4) "Malformed stdin token expected rc=4, got $($rQuote.Rc)"
    $rOver = Run-Qpk $ws @("publish", "--remote", $srvUrl, "--token-stdin") (("a" * 205) + "`n")
    Assert-True ($rOver.Rc -eq 4) "Oversized stdin token expected rc=4, got $($rOver.Rc)"
    $rConf = Run-Qpk $ws @("publish", "--remote", $srvUrl, "--token", $tokLeg, "--token-stdin") "$tokGood`n"
    Assert-True ($rConf.Rc -eq 1) "Conflicting token flags expected rc=1, got $($rConf.Rc)"
    $rMis = Run-Qpk $ws @("info", "--token-stdin") "$tokGood`n"
    Assert-True ($rMis.Rc -eq 1) "Misplaced --token-stdin expected rc=1, got $($rMis.Rc)"
    $rNoRem = Run-Qpk $ws @("publish", "--token-stdin") "$tokGood`n"
    Assert-True ($rNoRem.Rc -eq 1) "publish --token-stdin without --remote expected rc=1, got $($rNoRem.Rc)"
    Write-Host "PASS A4_WRONG_EMPTY_MALFORMED_OVERSIZED_CONFLICT_REJECTED"

    # A7b: Legacy --token emits stderr warning and does not leak token
    $rLeg = Run-Qpk $ws @("publish", "--remote", $srvUrl, "--token", $tokLeg)
    Assert-True ($rLeg.Err.Contains("WARNING: --token is legacy/insecure")) "Missing legacy warning: $($rLeg.Err)"
    Assert-True ($rLeg.Rc -eq 7) "Legacy wrong token expected rc=7, got $($rLeg.Rc)"
    $rMissVal = Run-Qpk $ws @("serve", "--token")
    Assert-True ($rMissVal.Rc -eq 1) "Missing --token value expected rc=1, got $($rMissVal.Rc)"
    Write-Host "PASS A7_LEGACY_TOKEN_DOCUMENTED_AND_WARNED"

    # C3: Cancel confirmation in IDE changes nothing (lock + cache + src + manifest intact)
    $cacheDir = Join-Path $ws ".qpk\cache\keep-1.0.0"
    New-Item -ItemType Directory -Path $cacheDir -Force | Out-Null
    "cached" | Set-Content (Join-Path $cacheDir "keep.ydv") -Encoding ASCII
    $lockPath = Join-Path $ws "qadav.lock"
    $pkgPath = Join-Path $ws "qadav.pkg"
    $srcPath = Join-Path $ws "src\main.ydv"
    $pkgBefore = Get-Content $pkgPath -Raw
    $srcBefore = Get-Content $srcPath -Raw

    [void][QpkSecLockHarness]::Click($hwnd, 461) # Clean -> Cancel
    Answer-Confirm $idePid "Confirm QPK Clean" $false
    Wait-Ctrl $hwnd 405 "Cancelled by user: clean" | Out-Null
    Assert-True (Test-Path $lockPath) "Cancel Clean deleted qadav.lock!"
    Assert-True (Test-Path (Join-Path $cacheDir "keep.ydv")) "Cancel Clean deleted cache!"

    [void][QpkSecLockHarness]::Click($hwnd, 462) # Cache clean -> Cancel
    Answer-Confirm $idePid "Confirm QPK Cache Clean" $false
    Wait-Ctrl $hwnd 405 "Cancelled by user: cache clean" | Out-Null
    Assert-True (Test-Path (Join-Path $cacheDir "keep.ydv")) "Cancel Cache Clean deleted cache!"
    Assert-True (Test-Path $lockPath) "Cancel Cache Clean deleted qadav.lock!"
    Write-Host "PASS C3_CANCEL_CONFIRMATION_CHANGES_NOTHING"

    # Stop server & close IDE cleanly
    [void][QpkSecLockHarness]::Click($hwnd, 464)
    Wait-Ctrl $hwnd 465 "stopped" 6000 | Out-Null
    [void][QpkSecLockHarness]::Click($hwnd, 406)
    Assert-True ($ide.WaitForExit(5000)) "IDE did not exit cleanly"
    $ide.Refresh(); $ide.Dispose(); $ide = $null

    # A5 & A6: Zero secret leaks + zeroize verification + balanced handles
    $soRaw = if (Test-Path $so) { Get-Content $so -Raw } else { "" }
    $seRaw = if (Test-Path $se) { Get-Content $se -Raw } else { "" }
    $allTxt = ($seenUi -join "`n") + "`n" + ($seenLogs -join "`n") + "`n" + $soRaw + "`n" + $seRaw
    Assert-True (-not $allTxt.Contains($tokGood)) "SECRET LEAK: tokGood exposed!"
    Assert-True (-not $allTxt.Contains($tokBad)) "SECRET LEAK: tokBad exposed!"
    Assert-True (-not $allTxt.Contains($tokLeg)) "SECRET LEAK: tokLeg exposed!"
    Write-Host "PASS A5_TOKEN_ABSENT_FROM_ALL_OUTPUT"

    $kvQ = Parse-TagKv $so "IDE_QPK_RESULT"
    $kvS = Parse-TagKv $so "IDE_SRV_RESULT"
    Assert-True ($kvQ["tok_stdin"] -eq "1" -and $kvQ["tok_zero"] -eq "1") "QPK tok_stdin/tok_zero mismatch: $($kvQ['tok_stdin'])/$($kvQ['tok_zero'])"
    Assert-True ($kvS["tok_stdin"] -eq "1" -and $kvS["tok_zero"] -eq "1") "SRV tok_stdin/tok_zero mismatch: $($kvS['tok_stdin'])/$($kvS['tok_zero'])"
    Assert-True ($kvQ["h_open"] -eq $kvQ["h_close"] -and [int64]$kvQ["h_open"] -gt 0) "QPK handle mismatch: $($kvQ['h_open'])/$($kvQ['h_close'])"
    Assert-True ($kvS["h_open"] -eq $kvS["h_close"] -and [int64]$kvS["h_open"] -gt 0) "SRV handle mismatch: $($kvS['h_open'])/$($kvS['h_close'])"
    Write-Host ("PASS A6_TOKEN_BUFFERS_ZEROIZED_AND_HANDLES qpk_h={0}/{1} srv_h={2}/{3} qpk_zero={4} srv_zero={5}" -f $kvQ["h_open"], $kvQ["h_close"], $kvS["h_open"], $kvS["h_close"], $kvQ["tok_zero"], $kvS["tok_zero"])

    # B1, B2, B7: Independent OS process holds LockFileEx on .qpk\.qpk.oslock
    $oslock = Join-Path $ws ".qpk\.qpk.oslock"
    $readyFlag = Join-Path $ws "_lh_ready.tmp"
    $holder = Start-LockHolder $oslock 1200 $readyFlag

    # B1/B2a: Mutator with short timeout rejected cleanly (rc=9)
    $rContend = Run-Qpk $ws @("add", "dep_a", "*", "--lock-timeout-ms", "200")
    Assert-True ($rContend.Rc -eq 9 -and $rContend.Out.Contains("Workspace is locked by another qpk process")) "Expected rc=9 contention, got $($rContend.Rc): $($rContend.Out)"

    # B7: Read-only commands stay functional while OS lock is held!
    Assert-True ((Run-Qpk $ws @("info")).Rc -eq 0) "info blocked under lock!"
    Assert-True ((Run-Qpk $ws @("tree")).Rc -eq 0) "tree blocked under lock!"
    Assert-True ((Run-Qpk $ws @("key", "list")).Rc -eq 0) "key list blocked under lock!"
    Assert-True ((Run-Qpk $ws @("registry", "list")).Rc -eq 0) "registry list blocked under lock!"
    Assert-True ((Run-Qpk $ws @("registry", "search", "sl_demo")).Rc -eq 0) "registry search blocked under lock!"
    Write-Host "PASS B1_CONTENTION_TIMEOUT_AND_B7_READONLY_AVAILABLE"

    # B2b: Second mutator with longer timeout waits safely until holder exits & succeeds (rc=0)!
    $rWait = Run-Qpk $ws @("lock", "--lock-timeout-ms", "3000")
    Assert-True ($rWait.Rc -eq 0 -and $rWait.Out.Contains("Wrote qadav.lock")) "Waiting mutator failed: $($rWait.Rc) $($rWait.Out)"
    $holder.WaitForExit(); $holder.Dispose(); $holder = $null
    Write-Host "PASS B2_SECOND_MUTATOR_WAITS_SAFELY_AND_SUCCEEDS"

    # B3: Lock immediately free after normal completion
    Assert-True ([QpkSecLockHarness]::TryAcquireAndRelease($oslock)) "Lock still held after normal completion!"
    Write-Host "PASS B3_LOCK_RELEASED_ON_NORMAL_EXIT"

    # B4: Lock automatically released by OS kernel after forced termination
    $holder = Start-LockHolder $oslock 60000 $readyFlag
    Stop-Process -Id $holder.Id -Force
    $holder.WaitForExit(3000) | Out-Null
    $holder.Dispose(); $holder = $null
    $rAfterKill = Run-Qpk $ws @("lock", "--lock-timeout-ms", "500")
    Assert-True ($rAfterKill.Rc -eq 0) "Lock not released after forced termination: $($rAfterKill.Rc) $($rAfterKill.Out)"
    Write-Host "PASS B4_LOCK_RELEASED_AFTER_FORCED_TERMINATION"

    # B5: Invalid timeout & invalid lock path (oslock replaced with directory)
    Assert-True ((Run-Qpk $ws @("lock", "--lock-timeout-ms", "99999")).Rc -eq 1) "Bad timeout >60000 accepted!"
    Assert-True ((Run-Qpk $ws @("lock", "--lock-timeout-ms", "abc")).Rc -eq 1) "Non-numeric timeout accepted!"
    Remove-Item $oslock -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Path $oslock -Force | Out-Null
    $rBadPath = Run-Qpk $ws @("lock")
    Assert-True ($rBadPath.Rc -eq 9 -and $rBadPath.Out.Contains("Cannot open OS workspace lock")) "Invalid lock path not rejected: $($rBadPath.Rc) $($rBadPath.Out)"
    Remove-Item $oslock -Recurse -Force
    Write-Host "PASS B5_INVALID_TIMEOUT_AND_LOCK_PATH_HANDLED"

    # B6: Rollback and recover still work under LockFileEx
    Assert-True ((Run-Qpk $ws @("install")).Rc -eq 0) "install failed"
    $origLock = Get-Content $lockPath -Raw
    Assert-True ((Run-Qpk $ws @("install")).Rc -eq 0) "install 2 failed"
    "MUTATED`n" | Set-Content $lockPath -Encoding ASCII
    Assert-True ((Run-Qpk $ws @("rollback")).Rc -eq 0) "rollback failed"
    Assert-True ((Get-Content $lockPath -Raw) -eq $origLock) "rollback did not restore lock"
    "IN_PROGRESS|install`n" | Set-Content (Join-Path $ws ".qpk\tx_state") -NoNewline -Encoding ASCII
    Assert-True ((Run-Qpk $ws @("recover")).Rc -eq 0) "recover failed"
    Assert-True ((Get-Content (Join-Path $ws ".qpk\tx_state") -Raw).Contains("ROLLED_BACK|recover")) "recover state wrong"
    Write-Host "PASS B6_ROLLBACK_AND_RECOVER_OK"

    # C1, C2, C4: clean removes qadav.lock ONLY; cache clean removes .qpk\cache ONLY; src & manifest intact
    $depFile = Join-Path $ws ".qpk\deps\keep_dep.ydv"
    "dep" | Set-Content $depFile -Encoding ASCII
    $rClean = Run-Qpk $ws @("clean")
    Assert-True ($rClean.Rc -eq 0 -and $rClean.Out.Contains("lockfile only")) "clean message wrong: $($rClean.Out)"
    Assert-True (-not (Test-Path $lockPath)) "clean did not delete qadav.lock"
    Assert-True (Test-Path $depFile) "clean deleted .qpk\deps!"
    Assert-True (Test-Path (Join-Path $cacheDir "keep.ydv")) "clean deleted .qpk\cache!"
    Write-Host "PASS C1_CLEAN_LOCKFILE_ONLY"

    Assert-True ((Run-Qpk $ws @("lock")).Rc -eq 0) "re-lock failed"
    $rCcl = Run-Qpk $ws @("cache", "clean")
    Assert-True ($rCcl.Rc -eq 0 -and $rCcl.Out.Contains("Scope: .qpk\cache only")) "cache clean message wrong: $($rCcl.Out)"
    Assert-True (-not (Test-Path (Join-Path $cacheDir "keep.ydv"))) "cache clean did not remove cache!"
    Assert-True (Test-Path $lockPath) "cache clean deleted qadav.lock!"
    Assert-True (Test-Path $depFile) "cache clean deleted .qpk\deps!"
    Assert-True ((Get-Content $pkgPath -Raw) -eq $pkgBefore) "qadav.pkg modified!"
    Assert-True ((Get-Content $srcPath -Raw) -eq $srcBefore) "src/main.ydv modified!"
    Write-Host "PASS C2_CACHE_CLEAN_ONLY_AND_C4_SOURCES_MANIFEST_INTACT"

    Write-Host "QPK_SEC_LOCK_TESTS_RC=0"
    exit 0
} finally {
    if ($null -ne $holder) { try { if (-not $holder.HasExited) { $holder.Kill() }; $holder.Dispose() } catch {} }
    if ($null -ne $ide) { try { if (-not $ide.HasExited) { $ide.Kill() }; $ide.Dispose() } catch {} }
    Remove-Item $ws, $so, $se -Recurse -Force -ErrorAction SilentlyContinue
    Get-ChildItem (Join-Path $repoRoot "bin") -Filter "_qpk_srv_*.ready" -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
    Pop-Location
}
