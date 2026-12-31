# tests/run_ide_qpk_tests.ps1
# Deterministic E2E regression suite for ECO-03 QPK UI Panel & Debug(415) compile-first flow.
# Drives REAL qadav_ide.exe Win32 GUI buttons + GetMessageA loop + real qpk.exe / qyn_native.exe / qadav_dbg.exe.

param(
    [int]$ProcTimeoutMs = 20000
)

$ErrorActionPreference = "Stop"

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Text;

public static class IdeQpkHarness {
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

    public static string ReadCtrl(IntPtr hDlg, int id, uint timeoutMs = 250) {
        IntPtr hc = GetDlgItem(hDlg, id);
        if (hc == IntPtr.Zero) return "";
        var sb = new StringBuilder(65536);
        IntPtr res;
        IntPtr ok = SendMessageTimeoutA(hc, 0x000D, new IntPtr(sb.Capacity), sb, 0x0002, timeoutMs, out res);
        return (ok == IntPtr.Zero) ? "<TIMEOUT>" : sb.ToString();
    }

    public static void SetCtrl(IntPtr hDlg, int id, string txt) {
        IntPtr hc = GetDlgItem(hDlg, id);
        if (hc != IntPtr.Zero) SendMessageA(hc, 0x000C, IntPtr.Zero, txt);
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
}
"@

$repoRoot = Split-Path -Parent $PSScriptRoot
$ideExe = Join-Path $repoRoot "bin\qadav_ide.exe"
$qpkExe = Join-Path $repoRoot "bin\qpk.exe"
$ws = Join-Path $repoRoot "bin\_qpk_ui_ws"
$emptyWs = Join-Path $repoRoot "bin\_qpk_ui_empty"

function Assert-True([bool]$cond, [string]$msg) {
    if (-not $cond) { throw "ASSERT FAIL: $msg" }
}

function Wait-Out([IntPtr]$h, [string]$sub, [int]$ms = 6000) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.ElapsedMilliseconds -lt $ms) {
        $t = [IdeQpkHarness]::ReadCtrl($h, 405, 250)
        if ($t.Contains($sub)) { return $t }
        Start-Sleep -Milliseconds 30
    }
    throw "Timeout waiting for output '$sub' (last='$([IdeQpkHarness]::ReadCtrl($h, 405, 200))')"
}

function Wait-QpkStatus([IntPtr]$h, [string]$sub, [int]$ms = 6000) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.ElapsedMilliseconds -lt $ms) {
        $t = [IdeQpkHarness]::ReadCtrl($h, 444, 200)
        if ($t.Contains($sub)) { return $t }
        Start-Sleep -Milliseconds 30
    }
    throw "Timeout waiting for QPK status '$sub' (last='$([IdeQpkHarness]::ReadCtrl($h, 444, 200))')"
}

function Wait-DbgStatus([IntPtr]$h, [string]$sub, [int]$ms = 8000) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.ElapsedMilliseconds -lt $ms) {
        $t = [IdeQpkHarness]::ReadCtrl($h, 412, 200)
        if ($t.Contains($sub)) { return $t }
        Start-Sleep -Milliseconds 30
    }
    throw "Timeout waiting for DBG status '$sub' (last='$([IdeQpkHarness]::ReadCtrl($h, 412, 200))')"
}

function Start-Ide([string[]]$ideArgs, [string]$soFile) {
    Remove-Item $soFile -ErrorAction SilentlyContinue
    $seFile = "$soFile.err"
    Remove-Item $seFile -ErrorAction SilentlyContinue
    $p = Start-Process -FilePath $ideExe -ArgumentList $ideArgs -WorkingDirectory $repoRoot -WindowStyle Hidden -RedirectStandardOutput $soFile -RedirectStandardError $seFile -PassThru
    [void]$p.Handle
    $h = [IntPtr]::Zero
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.ElapsedMilliseconds -lt 6000 -and $h -eq [IntPtr]::Zero -and -not $p.HasExited) {
        Start-Sleep -Milliseconds 25
        $h = [IdeQpkHarness]::FindIdeDialog([uint32]$p.Id)
    }
    Assert-True ($h -ne [IntPtr]::Zero) "IDE window did not appear"
    return @{ Proc = $p; Hwnd = $h; Out = $soFile; Err = $seFile }
}

function Stop-Ide($ctx) {
    if (-not $ctx.Proc.HasExited) {
        [void][IdeQpkHarness]::Click($ctx.Hwnd, 406) # Close
        if (-not $ctx.Proc.WaitForExit(4000)) { $ctx.Proc.Kill(); $ctx.Proc.WaitForExit(2000) | Out-Null }
    }
    $ctx.Proc.WaitForExit(); $ctx.Proc.Refresh()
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
    Remove-Item $ws, $emptyWs -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Path $ws, $emptyWs -Force | Out-Null

    # Prepare local registry in $ws with two versions of math_lib (1.0.0 and 1.2.0)
    $pub1 = Join-Path $ws "_pub1"
    $pub2 = Join-Path $ws "_pub2"
    New-Item -ItemType Directory -Path "$pub1\src", "$pub2\src" -Force | Out-Null
    Push-Location $ws
    & $qpkExe registry init | Out-Null
    Assert-True ($LASTEXITCODE -eq 0) "registry init failed"
    Pop-Location

    "name = `"math_lib`"`nversion = `"1.0.0`"`nentry = `"src/math_lib.ydv`"`n" | Set-Content "$pub1\qadav.pkg" -Encoding ASCII
    "process ml_add(int64 a, int64 b) -> int64 { yield a + b; }`n" | Set-Content "$pub1\src\math_lib.ydv" -Encoding ASCII
    "name = `"math_lib`"`nversion = `"1.2.0`"`nentry = `"src/math_lib.ydv`"`n" | Set-Content "$pub2\qadav.pkg" -Encoding ASCII
    "process ml_add(int64 a, int64 b) -> int64 { yield a + b; }`n" | Set-Content "$pub2\src\math_lib.ydv" -Encoding ASCII

    # Copy pub1 & pub2 manifest+src into $ws temporarily to publish both into $ws\.qpk_registry
    Copy-Item "$pub1\qadav.pkg" "$ws\qadav.pkg" -Force
    New-Item -ItemType Directory -Path "$ws\src" -Force | Out-Null
    Copy-Item "$pub1\src\math_lib.ydv" "$ws\src\math_lib.ydv" -Force
    Push-Location $ws
    & $qpkExe publish | Out-Null; Assert-True ($LASTEXITCODE -eq 0) "publish 1.0.0 failed"
    Copy-Item "$pub2\qadav.pkg" "$ws\qadav.pkg" -Force
    & $qpkExe publish | Out-Null; Assert-True ($LASTEXITCODE -eq 0) "publish 1.2.0 failed"
    Remove-Item "$ws\qadav.pkg", "$ws\src\math_lib.ydv" -Force
    Pop-Location

    $so = Join-Path $repoRoot "bin\_qpk_ui_so.txt"

    # Q1..Q7: Full QPK UI Panel workflow driven via REAL Win32 buttons
    $ide = Start-Ide @("--qpk-dir=$ws", "--qpk-emit-summary") $so
    try {
        $h = $ide.Hwnd

        # Q1: Init + Info + Tree + Refr
        [IdeQpkHarness]::SetCtrl($h, 431, "demo_app")
        [void][IdeQpkHarness]::Click($h, 442) # Init
        Wait-Out $h "Initialized qadav.pkg" | Out-Null
        Wait-QpkStatus $h "ok (rc=0)" | Out-Null

        [void][IdeQpkHarness]::Click($h, 433) # Info
        $oInfo = Wait-Out $h 'name = "demo_app"'
        Assert-True ($oInfo.Contains("lock: MISSING")) "Expected lock: MISSING"
        Wait-QpkStatus $h "ok (rc=0)" | Out-Null

        [void][IdeQpkHarness]::Click($h, 434) # Tree
        Wait-Out $h "(no dependencies)" | Out-Null
        Wait-QpkStatus $h "ok (rc=0)" | Out-Null

        [void][IdeQpkHarness]::Click($h, 443) # Refr
        Wait-Out $h 'name = "demo_app"' | Out-Null
        Wait-QpkStatus $h "ok (rc=0)" | Out-Null
        Write-Host "PASS Q1_INIT_INFO_TREE_REFR"

        # Q2: Invalid manifest (empty dir) + client-side input sanitization
        [IdeQpkHarness]::SetCtrl($h, 430, $emptyWs)
        [void][IdeQpkHarness]::Click($h, 433) # Info on empty dir
        Wait-Out $h "Missing qadav.pkg" | Out-Null
        Wait-QpkStatus $h "failed (rc=2)" | Out-Null

        [IdeQpkHarness]::SetCtrl($h, 430, $ws)
        [IdeQpkHarness]::SetCtrl($h, 431, "bad;pkg")
        [IdeQpkHarness]::SetCtrl($h, 432, "*")
        [void][IdeQpkHarness]::Click($h, 437) # Add invalid name
        Wait-Out $h "invalid or missing package name" | Out-Null
        Wait-QpkStatus $h "invalid pkg name (rc=4)" | Out-Null

        [IdeQpkHarness]::SetCtrl($h, 432, 'bad"q')
        [void][IdeQpkHarness]::Click($h, 436) # Search invalid query
        Wait-Out $h "invalid or missing search query" | Out-Null
        Wait-QpkStatus $h "invalid query (rc=4)" | Out-Null
        Write-Host "PASS Q2_INVALID_MANIFEST_AND_INPUTS"

        # Q3: Registry List & Search
        [void][IdeQpkHarness]::Click($h, 435) # List
        $oList = Wait-Out $h "math_lib|1.2.0"
        Wait-QpkStatus $h "ok (rc=0)" | Out-Null
        Assert-True ($oList.Contains("math_lib|1.0.0")) "Missing 1.0.0 in registry list"

        [IdeQpkHarness]::SetCtrl($h, 432, "math_lib")
        [void][IdeQpkHarness]::Click($h, 436) # Search hit
        Wait-Out $h "PKG|math_lib|1.2.0" | Out-Null
        Wait-QpkStatus $h "ok (rc=0)" | Out-Null

        [IdeQpkHarness]::SetCtrl($h, 432, "no_such_pkg_xyz")
        [void][IdeQpkHarness]::Click($h, 436) # Search miss
        Wait-Out $h "No matching packages" | Out-Null
        Wait-QpkStatus $h "ok (rc=0)" | Out-Null
        Write-Host "PASS Q3_REGISTRY_LIST_SEARCH"

        # Q4: Add -> Tree -> Install (SemVer ^1.0.0 -> 1.2.0) -> Verify -> Update -> Tamper Verify fail -> Remove -> Remove missing
        [IdeQpkHarness]::SetCtrl($h, 431, "math_lib")
        [IdeQpkHarness]::SetCtrl($h, 432, "^1.0.0")
        [void][IdeQpkHarness]::Click($h, 437) # Add
        Wait-Out $h "Added dependency to qadav.pkg" | Out-Null
        Wait-QpkStatus $h "ok (rc=0)" | Out-Null

        [void][IdeQpkHarness]::Click($h, 434) # Tree
        Wait-Out $h 'math_lib = "^1.0.0"' | Out-Null
        Wait-QpkStatus $h "ok (rc=0)" | Out-Null

        [void][IdeQpkHarness]::Click($h, 439) # Install
        Wait-Out $h "installed math_lib@1.2.0" | Out-Null
        Wait-QpkStatus $h "ok (rc=0)" | Out-Null
        Assert-True (Test-Path "$ws\qadav.lock") "qadav.lock not created"

        [void][IdeQpkHarness]::Click($h, 441) # Verify OK
        Wait-Out $h "LOCK VERIFIED" | Out-Null
        Wait-QpkStatus $h "ok (rc=0)" | Out-Null

        [void][IdeQpkHarness]::Click($h, 440) # Update
        Wait-Out $h "Wrote qadav.lock" | Out-Null
        Wait-QpkStatus $h "ok (rc=0)" | Out-Null

        # Tamper lock -> Verify must fail (rc=1)
        "tampered_lock_data`n" | Set-Content "$ws\qadav.lock" -Encoding ASCII
        [void][IdeQpkHarness]::Click($h, 441) # Verify fail
        Wait-Out $h "LOCK MISMATCH" | Out-Null
        Wait-QpkStatus $h "failed (rc=1)" | Out-Null

        # Restore lock via Install so Q6 build can verify clean workspace
        [void][IdeQpkHarness]::Click($h, 439) # Install
        Wait-Out $h "Wrote qadav.lock" | Out-Null
        Wait-QpkStatus $h "ok (rc=0)" | Out-Null

        [IdeQpkHarness]::SetCtrl($h, 431, "math_lib")
        [void][IdeQpkHarness]::Click($h, 438) # Remove
        Wait-Out $h "Removed dependency from qadav.pkg" | Out-Null
        Wait-QpkStatus $h "ok (rc=0)" | Out-Null

        [void][IdeQpkHarness]::Click($h, 438) # Remove again -> nonzero exit (rc=1)
        Wait-Out $h "Dependency not found" | Out-Null
        Wait-QpkStatus $h "failed (rc=1)" | Out-Null
        Write-Host "PASS Q4_ADD_INSTALL_VERIFY_TAMPER_UPDATE_REMOVE"

        # Q5: Missing package install failure (rc=3)
        [IdeQpkHarness]::SetCtrl($h, 431, "missing_dep")
        [IdeQpkHarness]::SetCtrl($h, 432, "*")
        [void][IdeQpkHarness]::Click($h, 437) # Add missing_dep
        Wait-Out $h "Added dependency to qadav.pkg" | Out-Null
        Wait-QpkStatus $h "ok (rc=0)" | Out-Null
        [void][IdeQpkHarness]::Click($h, 439) # Install -> fail
        Wait-Out $h "No compatible version" | Out-Null
        Wait-QpkStatus $h "failed (rc=3)" | Out-Null
        [void][IdeQpkHarness]::Click($h, 438) # Remove missing_dep
        Wait-Out $h "Removed dependency from qadav.pkg" | Out-Null
        Wait-QpkStatus $h "ok (rc=0)" | Out-Null
        Write-Host "PASS Q5_MISSING_PKG_FAIL"

        # Q6: UI responsiveness & handle balance after repeated QPK ops
        $swP = [Diagnostics.Stopwatch]::StartNew()
        $pingOk = [IdeQpkHarness]::Ping($h, 250)
        $swP.Stop()
        Assert-True ($pingOk -and $swP.ElapsedMilliseconds -lt 200) "UI ping slow: $($swP.ElapsedMilliseconds)ms"
        Stop-Ide $ide
        $kv = Parse-LastKv $so "IDE_QPK_RESULT"
        Assert-True ($kv["h_open"] -eq $kv["h_close"] -and [int64]$kv["h_open"] -gt 0) "Handle leak: $($kv["h_open"])/$($kv["h_close"])"
        Write-Host ("PASS Q6_RESPONSIVE_AND_HANDLES ping_ms={0} jobs_done={1} handles={2}/{3}" -f $swP.ElapsedMilliseconds, $kv["jobs_done"], $kv["h_open"], $kv["h_close"])
    } finally {
        Stop-Ide $ide
    }

    # Q7: Build after package operation
    Push-Location $ws
    & (Join-Path $repoRoot "bin\qyn_cli.exe") build src\main.ydv -o app_pkg.exe | Out-Host
    Assert-True ($LASTEXITCODE -eq 0) "Build after QPK ops failed"
    Pop-Location
    Write-Host "PASS Q7_BUILD_AFTER_QPK"

    # Q8: Busy rejection when background job is running + Stop cancel cleanup
    $childExe = Join-Path $repoRoot "bin\_ide_bg_child.exe"
    if (Test-Path $childExe) {
        $so8 = Join-Path $repoRoot "bin\_qpk_ui_q8.txt"
        $ide8 = Start-Ide @("--qpk-dir=$ws", "--bg-cmd=`"$childExe sleep10`"", "--bg-auto-close") $so8
        try {
            Start-Sleep -Milliseconds 200
            [void][IdeQpkHarness]::Click($ide8.Hwnd, 433) # QPK Info while bg running -> busy!
            Wait-QpkStatus $ide8.Hwnd "busy" | Out-Null
            Assert-True ([IdeQpkHarness]::Ping($ide8.Hwnd, 250)) "UI hung during bg+QPK conflict"
            [void][IdeQpkHarness]::Click($ide8.Hwnd, 407) # Stop bg job
            Assert-True ($ide8.Proc.WaitForExit(5000)) "IDE did not exit after Stop"
            $kv8 = Parse-LastKv $so8 "IDE_BG_RESULT"
            Assert-True ([int64]$kv8["busy_rejects"] -ge 1 -and $kv8["cancelled"] -eq "1" -and $kv8["h_open"] -eq $kv8["h_close"]) "Q8 failed"
            Write-Host ("PASS Q8_CONFLICT_BUSY_AND_CANCEL busy_rejects={0} cancelled={1} handles={2}/{3}" -f $kv8["busy_rejects"], $kv8["cancelled"], $kv8["h_open"], $kv8["h_close"])
        } finally {
            Stop-Ide $ide8
            Remove-Item $so8, "$so8.err" -ErrorAction SilentlyContinue
        }
    }

    # Q9a: Explicit Debug (415) compile-first flow (valid program -> generates .qdbg -> attaches -> Stop cleanup)
    $so9a = Join-Path $repoRoot "bin\_qpk_ui_q9a.txt"
    $qdbgTmp = Join-Path $repoRoot "bin\_ide_tmp.exe.qdbg"
    Remove-Item $qdbgTmp -ErrorAction SilentlyContinue
    $ide9a = Start-Ide @("--dbg-emit-summary") $so9a
    try {
        [IdeQpkHarness]::SetCtrl($ide9a.Hwnd, 402, "process main() -> int64 {`r`n    int64 x = 42;`r`n    yield x;`r`n}`r`n")
        [void][IdeQpkHarness]::Click($ide9a.Hwnd, 415) # Real Debug button (compile_first=1!)
        Wait-Out $ide9a.Hwnd "Paused before entry" 10000 | Out-Null
        Assert-True (Test-Path $qdbgTmp) "Missing .qdbg after Debug(415) compile-first!"
        Assert-True ([IdeQpkHarness]::Ping($ide9a.Hwnd, 250)) "UI hung during Debug(415)"
        [void][IdeQpkHarness]::Click($ide9a.Hwnd, 407) # Stop
        Wait-DbgStatus $ide9a.Hwnd "cancelled" 5000 | Out-Null
        Stop-Ide $ide9a
        $kv9a = Parse-LastKv $so9a "IDE_DBG_RESULT"
        Assert-True ($kv9a["cancelled"] -eq "1" -and $kv9a["h_open"] -eq $kv9a["h_close"]) "Q9a failed"
        Write-Host ("PASS Q9A_DEBUG415_COMPILE_FIRST qdbg=PRESENT cancelled={0} handles={1}/{2}" -f $kv9a["cancelled"], $kv9a["h_open"], $kv9a["h_close"])
    } finally {
        Stop-Ide $ide9a
        Remove-Item $so9a, "$so9a.err" -ErrorAction SilentlyContinue
    }

    # Q9b: Debug (415) compile failure path
    $so9b = Join-Path $repoRoot "bin\_qpk_ui_q9b.txt"
    $ide9b = Start-Ide @("--dbg-emit-summary") $so9b
    try {
        [IdeQpkHarness]::SetCtrl($ide9b.Hwnd, 402, "process main( -> BROKEN SYNTAX {{{")
        [void][IdeQpkHarness]::Click($ide9b.Hwnd, 415) # Debug -> compile fail
        Wait-Out $ide9b.Hwnd "compilation failed" 8000 | Out-Null
        Assert-True ([IdeQpkHarness]::Ping($ide9b.Hwnd, 250)) "UI hung on compile fail"
        Stop-Ide $ide9b
        $kv9b = Parse-LastKv $so9b "IDE_DBG_RESULT"
        Assert-True ([int64]$kv9b["rc"] -ne 0 -and $kv9b["launch_err"] -eq "1") "Q9b expected nonzero rc & launch_err=1"
        Write-Host ("PASS Q9B_DEBUG415_COMPILE_FAIL rc={0} launch_err={1}" -f $kv9b["rc"], $kv9b["launch_err"])
    } finally {
        Stop-Ide $ide9b
        Remove-Item $so9b, "$so9b.err" -ErrorAction SilentlyContinue
    }

    # Q9c: Debug (415) compile timeout path
    $so9c = Join-Path $repoRoot "bin\_qpk_ui_q9c.txt"
    $ide9c = Start-Ide @("--dbg-emit-summary", "--dbg-compile-timeout-ms=1") $so9c
    try {
        [IdeQpkHarness]::SetCtrl($ide9c.Hwnd, 402, "process main() -> int64 {`r`n    int64 x = 42;`r`n    yield x;`r`n}`r`n")
        [void][IdeQpkHarness]::Click($ide9c.Hwnd, 415) # Debug -> compile timeout (10ms)
        Wait-Out $ide9c.Hwnd "timed out" 6000 | Out-Null
        Stop-Ide $ide9c
        $kv9c = Parse-LastKv $so9c "IDE_DBG_RESULT"
        Assert-True ($kv9c["rc"] -eq "124") "Q9c expected rc=124, got $($kv9c["rc"])"
        Write-Host ("PASS Q9C_DEBUG415_COMPILE_TIMEOUT rc={0}" -f $kv9c["rc"])
    } finally {
        Stop-Ide $ide9c
        Remove-Item $so9c, "$so9c.err" -ErrorAction SilentlyContinue
    }

    Write-Host "IDE_QPK_TESTS_RC=0"
    exit 0
} finally {
    Remove-Item $ws, $emptyWs, (Join-Path $repoRoot "bin\_qpk_ui_so.txt"), (Join-Path $repoRoot "bin\_qpk_ui_so.txt.err") -Recurse -Force -ErrorAction SilentlyContinue
    Pop-Location
}
