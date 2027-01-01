# tests/run_ide_qpk_adv_tests.ps1
# Deterministic E2E regression suite for ECO-03 Advanced QPK IDE Integration.
# Drives REAL qadav_ide.exe Win32 buttons, real MessageBoxA confirmation dialogs (IDYES=6 / IDNO=7),
# real qpk.exe CLI execution, real HTTP loopback calls against IDE-launched `qpk serve`,
# real overwrite/redaction security checks, and exact OS handle accounting.

param(
    [int]$TimeoutMs = 10000
)

$ErrorActionPreference = "Stop"

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Text;

public static class IdeQpkAdvHarness {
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
    [DllImport("user32.dll")] public static extern IntPtr SendMessageA(IntPtr hWnd, uint msg, IntPtr wp, IntPtr lp);
    [DllImport("user32.dll")] public static extern IntPtr SendMessageTimeoutW(IntPtr hWnd, uint msg, IntPtr wp, IntPtr lp, uint flags, uint timeout, out IntPtr result);
    [DllImport("user32.dll")] public static extern int GetWindowLongA(IntPtr hWnd, int nIndex);

    public static IntPtr FindDialogByTitle(uint targetPid, string titleSub) {
        IntPtr found = IntPtr.Zero;
        EnumWindows((h, lp) => {
            uint pid;
            GetWindowThreadProcessId(h, out pid);
            if (pid == targetPid && IsWindowVisible(h)) {
                var cb = new StringBuilder(64);
                GetClassNameW(h, cb, 64);
                var sb = new StringBuilder(256);
                GetWindowTextW(h, sb, 256);
                if (cb.ToString() == "#32770" && sb.ToString().Contains(titleSub)) {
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

    public static void SetCombo(IntPtr hDlg, int id, int idx) {
        IntPtr hc = GetDlgItem(hDlg, id);
        if (hc != IntPtr.Zero) SendMessageA(hc, 0x014E, new IntPtr(idx), IntPtr.Zero); // CB_SETCURSEL
    }

    public static int GetStyle(IntPtr hDlg, int id) {
        IntPtr hc = GetDlgItem(hDlg, id);
        if (hc == IntPtr.Zero) return 0;
        return GetWindowLongA(hc, -16); // GWL_STYLE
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
$ws = Join-Path $repoRoot "bin\_qpk_adv_ws"
$emptyWs = Join-Path $repoRoot "bin\_qpk_adv_empty"
$so = Join-Path $repoRoot "bin\_qpk_adv_so.txt"
$se = Join-Path $repoRoot "bin\_qpk_adv_so.txt.err"
$secretTok = "SuperSecretTok_98765"
$wrongTok = "WrongSecretTok_54321"
$seenOutTexts = New-Object System.Collections.Generic.List[string]

function Assert-True([bool]$cond, [string]$msg) {
    if (-not $cond) { throw "ASSERT FAIL: $msg" }
}

function Record-Out([IntPtr]$h) {
    $t = [IdeQpkAdvHarness]::ReadCtrl($h, 405, 300)
    if ($t -ne "" -and $t -ne "<TIMEOUT>") { [void]$seenOutTexts.Add($t) }
    return $t
}

function Wait-Out([IntPtr]$h, [string]$sub, [int]$ms = 10000) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.ElapsedMilliseconds -lt $ms) {
        $t = Record-Out $h
        if ($t.Contains($sub)) { return $t }
        Start-Sleep -Milliseconds 30
    }
    throw "Timeout waiting for output '$sub' (last='$(Record-Out $h)')"
}

function Wait-CtrlContains([IntPtr]$h, [int]$id, [string]$sub, [int]$ms = 10000) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.ElapsedMilliseconds -lt $ms) {
        $t = [IdeQpkAdvHarness]::ReadCtrl($h, $id, 250)
        if ($t.Contains($sub)) { return $t }
        Start-Sleep -Milliseconds 30
    }
    throw "Timeout waiting for ctrl $id '$sub' (last='$([IdeQpkAdvHarness]::ReadCtrl($h, $id, 200))')"
}

function Answer-Confirm([uint32]$idePid, [string]$titleSub, [bool]$yes, [int]$ms = 5000) {
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.ElapsedMilliseconds -lt $ms) {
        $md = [IdeQpkAdvHarness]::FindDialogByTitle($idePid, $titleSub)
        if ($md -ne [IntPtr]::Zero) {
            $btnId = if ($yes) { 6 } else { 7 } # IDYES=6, IDNO=7
            Assert-True ([IdeQpkAdvHarness]::Click($md, $btnId)) "Failed clicking confirm btn=$btnId on '$titleSub'"
            Start-Sleep -Milliseconds 40
            return
        }
        Start-Sleep -Milliseconds 25
    }
    throw "Confirmation dialog '$titleSub' did not appear"
}

function Start-Ide([string[]]$ideArgs, [string]$soFile) {
    Remove-Item $soFile, "$soFile.err" -ErrorAction SilentlyContinue
    $p = Start-Process -FilePath $ideExe -ArgumentList $ideArgs -WorkingDirectory $repoRoot -WindowStyle Hidden -RedirectStandardOutput $soFile -RedirectStandardError "$soFile.err" -PassThru
    [void]$p.Handle
    $h = [IntPtr]::Zero
    $sw = [Diagnostics.Stopwatch]::StartNew()
    while ($sw.ElapsedMilliseconds -lt 6000 -and $h -eq [IntPtr]::Zero -and -not $p.HasExited) {
        Start-Sleep -Milliseconds 25
        $h = [IdeQpkAdvHarness]::FindDialogByTitle([uint32]$p.Id, "Qadav Desktop IDE")
    }
    Assert-True ($h -ne [IntPtr]::Zero) "IDE window did not appear"
    return @{ Proc = $p; Hwnd = $h; Out = $soFile; Err = "$soFile.err" }
}

function Stop-Ide($ctx) {
    if ($null -eq $ctx) { return }
    if (-not $ctx.Proc.HasExited) {
        [void][IdeQpkAdvHarness]::Click($ctx.Hwnd, 406)
        if (-not $ctx.Proc.WaitForExit(5000)) {
            $ctx.Proc.Kill()
            [void]$ctx.Proc.WaitForExit(2000)
        }
    }
    $ctx.Proc.WaitForExit()
    $ctx.Proc.Refresh()
    $ctx.Proc.Dispose()
}

function Parse-LastKv([string]$soFile, [string]$tag) {
    $raw = if (Test-Path $soFile) { Get-Content $soFile -Raw } else { "" }
    $flat = ($raw -replace "`r?`n", " ") -replace '\s+', ' '
    $idx = $flat.LastIndexOf($tag)
    Assert-True ($idx -ge 0) "Missing $tag in stdout: $flat"
    $tail = $flat.Substring($idx + $tag.Length)
    $nextIdx = $tail.IndexOf("IDE_")
    if ($nextIdx -ge 0) { $tail = $tail.Substring(0, $nextIdx) }
    $m = @{}
    foreach ($tok in ($tail.Trim() -split '\s+')) {
        if ($tok -match '^([a-zA-Z0-9_]+)=(.+)$') { $m[$matches[1]] = $matches[2] }
    }
    return $m
}

function Http-Get([string]$url) {
    $req = [System.Net.HttpWebRequest]::Create($url)
    $req.Timeout = 2000
    $req.ReadWriteTimeout = 2000
    $resp = $req.GetResponse()
    try {
        $sr = New-Object System.IO.StreamReader($resp.GetResponseStream())
        $body = $sr.ReadToEnd()
        $sr.Close()
        return @{ Status = [int]$resp.StatusCode; Body = $body }
    } finally {
        $resp.Close()
    }
}

Push-Location $repoRoot
$ide = $null
$busyListener = $null
try {
    Remove-Item $ws, $emptyWs -Recurse -Force -ErrorAction SilentlyContinue
    Get-ChildItem (Join-Path $repoRoot "bin") -Filter "_qpk_srv_*.ready" -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Path $ws, $emptyWs -Force | Out-Null

    $ide = Start-Ide @("--qpk-dir=$ws", "--qpk-emit-summary") $so
    $h = $ide.Hwnd
    $idePid = [uint32]$ide.Proc.Id

    # Check ES_PASSWORD (0x0020) style is really set on token textbox 452
    $tokStyle = [IdeQpkAdvHarness]::GetStyle($h, 452)
    Assert-True (($tokStyle -band 0x20) -ne 0) "Token textbox 452 missing ES_PASSWORD style (style=$tokStyle)"

    # Initialize workspace project via existing Init button (442)
    [IdeQpkAdvHarness]::SetCtrl($h, 431, "adv_demo")
    [void][IdeQpkAdvHarness]::Click($h, 442)
    Wait-Out $h "Initialized qadav.pkg" | Out-Null
    Wait-CtrlContains $h 444 "ok (rc=0)" | Out-Null

    # A1: keygen invalid, valid, keyring overwrite refuse, orphaned .key overwrite refuse
    [IdeQpkAdvHarness]::SetCtrl($h, 450, "bad;pub")
    [void][IdeQpkAdvHarness]::Click($h, 454) # Keygen
    Wait-Out $h "invalid or missing publisher" | Out-Null
    Wait-CtrlContains $h 444 "invalid publisher (rc=4)" | Out-Null

    [IdeQpkAdvHarness]::SetCtrl($h, 450, "pub1")
    [void][IdeQpkAdvHarness]::Click($h, 454) # Keygen pub1
    $oKg = Wait-Out $h "Generated OS-CSPRNG Ed25519 key for publisher 'pub1'"
    Wait-CtrlContains $h 444 "ok (rc=0)" | Out-Null
    $keyFile1 = Join-Path $ws ".qpk\keys\pub1.key"
    Assert-True (Test-Path $keyFile1) "Missing pub1.key"
    $keyRaw1 = Get-Content $keyFile1 -Raw
    Assert-True ($keyRaw1 -match 'seckey=([0-9a-fA-F]{128})') "pub1.key missing 128-hex seckey"
    $privHex1 = $matches[1]
    Assert-True (-not $oKg.Contains("seckey=") -and -not $oKg.Contains($privHex1)) "Private key leaked in keygen output!"

    # Repeat keygen pub1 -> must refuse overwrite (keyring conflict, rc=4)
    [void][IdeQpkAdvHarness]::Click($h, 454)
    Wait-Out $h "keygen failed" | Out-Null
    Wait-CtrlContains $h 444 "failed (rc=4)" | Out-Null
    Assert-True ((Get-Content $keyFile1 -Raw) -eq $keyRaw1) "pub1.key was overwritten!"

    # Remove keyring.db leaving orphaned pub1.key -> keygen must STILL refuse overwrite (code=-9)
    $krFile = Join-Path $ws ".qpk\keyring.db"
    $krBackup = Get-Content $krFile -Raw
    Remove-Item $krFile -Force
    [void][IdeQpkAdvHarness]::Click($h, 454)
    Wait-Out $h "code=-9" | Out-Null
    Wait-CtrlContains $h 444 "failed (rc=4)" | Out-Null
    Assert-True ((Get-Content $keyFile1 -Raw) -eq $keyRaw1) "Orphaned pub1.key was overwritten!"
    Set-Content -Path $krFile -Value $krBackup -NoNewline -Encoding ASCII
    Write-Host "PASS A1_KEYGEN_OK_NO_OVERWRITE_ORPHAN_GUARD"

    # A2: key list, trust invalid/valid, rotate cancel/confirm, revoke missing/valid
    [IdeQpkAdvHarness]::SetCombo($h, 453, 0) # list
    [void][IdeQpkAdvHarness]::Click($h, 455) # Key
    Wait-Out $h "KEY|pub1|" | Out-Null
    Wait-CtrlContains $h 444 "ok (rc=0)" | Out-Null

    # trust invalid hex
    [IdeQpkAdvHarness]::SetCombo($h, 453, 1) # trust
    [IdeQpkAdvHarness]::SetCtrl($h, 450, "pub2")
    [IdeQpkAdvHarness]::SetCtrl($h, 451, "not_hex")
    [void][IdeQpkAdvHarness]::Click($h, 455)
    Wait-Out $h "requires valid publisher and 64-hex pubkey" | Out-Null
    Wait-CtrlContains $h 444 "invalid key args (rc=4)" | Out-Null

    # trust valid pub2 (derive a real 64-hex Ed25519 pubkey using pub1 keygen-style distinct test key: reuse valid 32-byte point)
    $pub2Pk = ([regex]::Match($keyRaw1, 'pubkey=([0-9a-fA-F]{64})')).Groups[1].Value
    [IdeQpkAdvHarness]::SetCtrl($h, 451, $pub2Pk)
    [void][IdeQpkAdvHarness]::Click($h, 455)
    Wait-Out $h "Trusted publisher key (ACTIVE)" | Out-Null
    Wait-CtrlContains $h 444 "ok (rc=0)" | Out-Null

    # rotate pub1 CANCEL -> must NOT rotate
    [IdeQpkAdvHarness]::SetCombo($h, 453, 2) # rotate
    [IdeQpkAdvHarness]::SetCtrl($h, 450, "pub1")
    [IdeQpkAdvHarness]::SetCtrl($h, 451, "")
    [void][IdeQpkAdvHarness]::Click($h, 455)
    Answer-Confirm $idePid "Confirm QPK Key Rotate" $false
    Wait-Out $h "Cancelled by user: key rotate" | Out-Null
    Assert-True (-not (Get-Content $krFile -Raw).Contains("ROTATED")) "Key rotated despite Cancel!"

    # rotate pub1 CONFIRM -> old becomes ROTATED
    [void][IdeQpkAdvHarness]::Click($h, 455)
    Answer-Confirm $idePid "Confirm QPK Key Rotate" $true
    Wait-Out $h "Rotated publisher key" | Out-Null
    Wait-CtrlContains $h 444 "ok (rc=0)" | Out-Null
    Assert-True ((Get-Content $krFile -Raw).Contains("ROTATED")) "Expected ROTATED entry in keyring"

    # revoke missing publisher -> rc=2
    [IdeQpkAdvHarness]::SetCombo($h, 453, 3) # revoke
    [IdeQpkAdvHarness]::SetCtrl($h, 450, "no_such_pub")
    [IdeQpkAdvHarness]::SetCtrl($h, 451, "")
    [void][IdeQpkAdvHarness]::Click($h, 455)
    Answer-Confirm $idePid "Confirm QPK Key Revoke" $true
    Wait-Out $h "Key not found to revoke" | Out-Null
    Wait-CtrlContains $h 444 "failed (rc=2)" | Out-Null

    # revoke pub2 -> rc=0
    [IdeQpkAdvHarness]::SetCtrl($h, 450, "pub2")
    [void][IdeQpkAdvHarness]::Click($h, 455)
    Answer-Confirm $idePid "Confirm QPK Key Revoke" $true
    Wait-Out $h "Revoked publisher key" | Out-Null
    Wait-CtrlContains $h 444 "ok (rc=0)" | Out-Null
    Assert-True ((Get-Content $krFile -Raw).Contains("REVOKED")) "Expected REVOKED entry in keyring"
    Write-Host "PASS A2_KEY_LIST_TRUST_ROTATE_REVOKE_MISSING"

    # A3: sign invalid, missing key, valid
    [IdeQpkAdvHarness]::SetCtrl($h, 450, "bad!pub")
    [void][IdeQpkAdvHarness]::Click($h, 456) # Sign
    Wait-Out $h "sign requires valid publisher name" | Out-Null
    Wait-CtrlContains $h 444 "invalid publisher (rc=4)" | Out-Null

    [IdeQpkAdvHarness]::SetCtrl($h, 450, "no_such_pub")
    [void][IdeQpkAdvHarness]::Click($h, 456) # Sign missing key
    Wait-Out $h "Signing failed" | Out-Null
    Wait-CtrlContains $h 444 "failed (rc=7)" | Out-Null

    [IdeQpkAdvHarness]::SetCtrl($h, 450, "pub1")
    [void][IdeQpkAdvHarness]::Click($h, 456) # Sign valid
    Wait-Out $h "Signed package -> qadav.sig" | Out-Null
    Wait-CtrlContains $h 444 "ok (rc=0)" | Out-Null
    Assert-True (Test-Path (Join-Path $ws "qadav.sig")) "qadav.sig not created"
    Write-Host "PASS A3_SIGN_OK_MISSING_INVALID"

    # A4: publish validation + local publish + duplicate failure
    [IdeQpkAdvHarness]::SetCtrl($h, 451, "ftp://invalid")
    [void][IdeQpkAdvHarness]::Click($h, 457) # Pub invalid URL
    Wait-Out $h "remote URL must start with http://" | Out-Null
    Wait-CtrlContains $h 444 "invalid remote url (rc=4)" | Out-Null

    [IdeQpkAdvHarness]::SetCtrl($h, 451, "")
    [IdeQpkAdvHarness]::SetCtrl($h, 452, $secretTok)
    [void][IdeQpkAdvHarness]::Click($h, 457) # Pub token without URL
    Wait-Out $h "token requires valid remote URL" | Out-Null
    Wait-CtrlContains $h 444 "invalid token (rc=4)" | Out-Null

    [IdeQpkAdvHarness]::SetCtrl($h, 452, "")
    [IdeQpkAdvHarness]::SetCtrl($h, 450, "pub1")
    [void][IdeQpkAdvHarness]::Click($h, 457) # Pub local signed
    Wait-Out $h "Published adv_demo@0.1.0" | Out-Null
    Wait-CtrlContains $h 444 "ok (rc=0)" | Out-Null

    [void][IdeQpkAdvHarness]::Click($h, 457) # Pub duplicate -> rc=1
    Wait-Out $h "Version already published" | Out-Null
    Wait-CtrlContains $h 444 "failed (rc=1)" | Out-Null
    Write-Host "PASS A4_PUBLISH_LOCAL_OK_DUP_INVALID"

    # A5: serve invalid port, valid start with ephemeral port 0 + token, ready confirmation, HTTP health,
    #     UI responsiveness + concurrent normal QPK op, duplicate reject, remote publish (ok + wrong token), clean stop
    [IdeQpkAdvHarness]::SetCtrl($h, 451, "99999")
    [void][IdeQpkAdvHarness]::Click($h, 463) # Serve bad port
    Wait-Out $h "port must be 0..65535" | Out-Null
    Wait-CtrlContains $h 465 "invalid port" | Out-Null

    [IdeQpkAdvHarness]::SetCtrl($h, 451, "0")
    [IdeQpkAdvHarness]::SetCtrl($h, 452, $secretTok)
    [void][IdeQpkAdvHarness]::Click($h, 463) # Serve start
    $srvLbl = Wait-CtrlContains $h 465 "running http://127.0.0.1:" 8000
    Assert-True ($srvLbl -match 'http://127\.0\.0\.1:(\d+)') "Missing bound port in status: $srvLbl"
    $srvPort = [int]$matches[1]
    $srvUrl = "http://127.0.0.1:$srvPort"

    $hr = Http-Get "$srvUrl/v1/health"
    Assert-True ($hr.Status -eq 200 -and $hr.Body.Contains('"ok":true')) "Health failed: $($hr.Status) $($hr.Body)"

    # UI ping + normal QPK Info while server is running!
    $swP = [Diagnostics.Stopwatch]::StartNew()
    $pingOk = [IdeQpkAdvHarness]::Ping($h, 250)
    $swP.Stop()
    Assert-True ($pingOk -and $swP.ElapsedMilliseconds -lt 200) "UI slow while server running: $($swP.ElapsedMilliseconds)ms"
    [void][IdeQpkAdvHarness]::Click($h, 433) # Info
    Wait-Out $h 'name = "adv_demo"' | Out-Null
    Wait-CtrlContains $h 444 "ok (rc=0)" | Out-Null

    # Duplicate Serve click -> rejected cleanly while original server keeps serving
    [void][IdeQpkAdvHarness]::Click($h, 463)
    Wait-Out $h "server already running" | Out-Null
    $hr2 = Http-Get "$srvUrl/v1/health"
    Assert-True ($hr2.Status -eq 200) "Original server broken after duplicate reject"

    # Remote publish wrong token -> fails rc=7 (401), token NOT leaked
    "name = `"adv_demo`"`nversion = `"0.2.0`"`nentry = `"src/main.ydv`"`n" | Set-Content (Join-Path $ws "qadav.pkg") -Encoding ASCII
    [IdeQpkAdvHarness]::SetCtrl($h, 450, "pub1")
    [IdeQpkAdvHarness]::SetCtrl($h, 451, $srvUrl)
    [IdeQpkAdvHarness]::SetCtrl($h, 452, $wrongTok)
    [void][IdeQpkAdvHarness]::Click($h, 457)
    Wait-Out $h "status=401" | Out-Null
    Wait-CtrlContains $h 444 "failed (rc=7)" | Out-Null

    # Remote publish right token -> succeeds rc=0!
    [IdeQpkAdvHarness]::SetCtrl($h, 452, $secretTok)
    [void][IdeQpkAdvHarness]::Click($h, 457)
    Wait-Out $h "Published remotely adv_demo@0.2.0" | Out-Null
    Wait-CtrlContains $h 444 "ok (rc=0)" | Out-Null

    # Stop server cleanly via StSrv (464)
    [void][IdeQpkAdvHarness]::Click($h, 464)
    Wait-CtrlContains $h 465 "stopped" 6000 | Out-Null
    $srvStopped = $false
    try { [void](Http-Get "$srvUrl/v1/health") } catch { $srvStopped = $true }
    Assert-True $srvStopped "Server still accepting connections after StSrv!"
    Write-Host ("PASS A5_SERVE_START_READY_DUP_REMOTE_PUB_STOP port={0} ping_ms={1}" -f $srvPort, $swP.ElapsedMilliseconds)

    # A6: Serve bind failure on busy port + unexpected external exit detection
    $busyListener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Loopback, 0)
    $busyListener.Start()
    $busyPort = $busyListener.LocalEndpoint.Port
    [IdeQpkAdvHarness]::SetCtrl($h, 451, "$busyPort")
    [IdeQpkAdvHarness]::SetCtrl($h, 452, "")
    [void][IdeQpkAdvHarness]::Click($h, 463)
    Wait-CtrlContains $h 465 "failed (rc=2)" 6000 | Out-Null
    $busyListener.Stop()
    $busyListener = $null

    [IdeQpkAdvHarness]::SetCtrl($h, 451, "0")
    [void][IdeQpkAdvHarness]::Click($h, 463)
    $lbl2 = Wait-CtrlContains $h 465 "running http://127.0.0.1:" 8000
    Assert-True ($lbl2 -match 'http://127\.0\.0\.1:(\d+)') "Missing port on 2nd serve"
    $srvPort2 = [int]$matches[1]
    # Kill ONLY the qpk.exe serve child belonging to our IDE process
    $killed = $false
    foreach ($gp in (Get-CimInstance Win32_Process -Filter "Name='qpk.exe' AND ParentProcessId=$idePid")) {
        if ($gp.CommandLine -like "*serve*--port 0*") {
            Stop-Process -Id $gp.ProcessId -Force
            $killed = $true
        }
    }
    Assert-True $killed "Could not find qpk.exe serve child to simulate unexpected exit"
    Wait-CtrlContains $h 465 "exited unexpectedly" 6000 | Out-Null
    Write-Host ("PASS A6_SERVE_BIND_FAIL_AND_UNEXPECTED_EXIT busy_port={0} killed_port={1}" -f $busyPort, $srvPort2)

    # A7: rollback cancel, missing snapshot (rc=2), valid restore
    [void][IdeQpkAdvHarness]::Click($h, 459) # Rollbk cancel
    Answer-Confirm $idePid "Confirm QPK Rollback" $false
    Wait-Out $h "Cancelled by user: rollback" | Out-Null

    [void][IdeQpkAdvHarness]::Click($h, 459) # Rollbk no snapshot -> rc=2
    Answer-Confirm $idePid "Confirm QPK Rollback" $true
    Wait-Out $h "No rollback snapshot available" | Out-Null
    Wait-CtrlContains $h 444 "failed (rc=2)" | Out-Null

    # Create valid snapshot via Install -> write known lock -> Install again -> Rollback restores old lock!
    [void][IdeQpkAdvHarness]::Click($h, 439) # Install (creates lock + snapshot NO_LOCK)
    Wait-Out $h "Wrote qadav.lock" | Out-Null
    Wait-CtrlContains $h 444 "ok (rc=0)" | Out-Null
    $lockPath = Join-Path $ws "qadav.lock"
    $origLock = Get-Content $lockPath -Raw
    [void][IdeQpkAdvHarness]::Click($h, 439) # Install again (snapshots $origLock!)
    Wait-Out $h "Wrote qadav.lock" | Out-Null
    Wait-CtrlContains $h 444 "ok (rc=0)" | Out-Null
    Set-Content -Path $lockPath -Value "MUTATED_LOCK`n" -Encoding ASCII
    [void][IdeQpkAdvHarness]::Click($h, 459) # Rollbk yes
    Answer-Confirm $idePid "Confirm QPK Rollback" $true
    Wait-Out $h "Rolled back to previous package state" | Out-Null
    Wait-CtrlContains $h 444 "ok (rc=0)" | Out-Null
    Assert-True ((Get-Content $lockPath -Raw) -eq $origLock) "Rollback did not restore qadav.lock!"
    Write-Host "PASS A7_ROLLBACK_CANCEL_INVALID_VALID"

    # A8: recover no-op + real IN_PROGRESS recovery
    [void][IdeQpkAdvHarness]::Click($h, 460) # Recov no-op
    Answer-Confirm $idePid "Confirm QPK Recover" $true
    Wait-Out $h "No interrupted transaction to recover" | Out-Null
    Wait-CtrlContains $h 444 "ok (rc=0)" | Out-Null

    $txFile = Join-Path $ws ".qpk\tx_state"
    Set-Content -Path $txFile -Value "IN_PROGRESS|install`n" -NoNewline -Encoding ASCII
    [void][IdeQpkAdvHarness]::Click($h, 460) # Recov IN_PROGRESS
    Answer-Confirm $idePid "Confirm QPK Recover" $true
    Wait-Out $h "Recovered interrupted installation" | Out-Null
    Wait-CtrlContains $h 444 "ok (rc=0)" | Out-Null
    Assert-True ((Get-Content $txFile -Raw).Contains("ROLLED_BACK|recover")) "tx_state not updated after recover"
    Write-Host "PASS A8_RECOVER_NOOP_AND_IN_PROGRESS"

    # A9: lock cancel + lock write (honest note: CLI has no cross-process OS mutex)
    [IdeQpkAdvHarness]::SetCtrl($h, 451, "")
    [void][IdeQpkAdvHarness]::Click($h, 458) # Lock cancel
    Answer-Confirm $idePid "Confirm QPK Lock" $false
    Wait-Out $h "Cancelled by user: lock" | Out-Null

    [void][IdeQpkAdvHarness]::Click($h, 458) # Lock confirm
    Answer-Confirm $idePid "Confirm QPK Lock" $true
    Wait-Out $h "Wrote qadav.lock" | Out-Null
    Wait-CtrlContains $h 444 "ok (rc=0)" | Out-Null
    Write-Host "PASS A9_LOCK_CANCEL_WRITE (OS LockFileEx on .qpk\\.qpk.oslock verified in run_ide_qpk_sec_lock_tests.ps1)"

    # A10: clean cancel keeps qadav.lock; clean confirm deletes qadav.lock ONLY
    Assert-True (Test-Path $lockPath) "qadav.lock missing before clean test"
    [void][IdeQpkAdvHarness]::Click($h, 461) # Clean cancel
    Answer-Confirm $idePid "Confirm QPK Clean" $false
    Wait-Out $h "Cancelled by user: clean" | Out-Null
    Assert-True (Test-Path $lockPath) "Clean deleted qadav.lock despite Cancel!"

    [void][IdeQpkAdvHarness]::Click($h, 461) # Clean confirm
    Answer-Confirm $idePid "Confirm QPK Clean" $true
    Wait-Out $h "Cleaned qadav.lock" | Out-Null
    Wait-CtrlContains $h 444 "ok (rc=0)" | Out-Null
    Assert-True (-not (Test-Path $lockPath)) "qadav.lock still present after Clean!"
    Assert-True (Test-Path (Join-Path $ws "qadav.pkg")) "qadav.pkg unexpectedly deleted by Clean!"
    Assert-True (Test-Path (Join-Path $ws "src\main.ydv")) "src/main.ydv unexpectedly deleted by Clean!"
    Write-Host "PASS A10_CLEAN_CANCEL_AND_CONFIRM_SAFE"

    # A11: cache clean when missing + cancel + confirm populated cache
    $cacheDir = Join-Path $ws ".qpk\cache"
    Remove-Item $cacheDir -Recurse -Force -ErrorAction SilentlyContinue
    [void][IdeQpkAdvHarness]::Click($h, 462) # Cache clean missing
    Answer-Confirm $idePid "Confirm QPK Cache Clean" $true
    $oCc0 = Wait-Out $h "Cache cleaned"
    Assert-True ($oCc0 -match 'removed entries=\s*0') "Expected removed entries=0, got: $oCc0"
    Wait-CtrlContains $h 444 "ok (rc=0)" | Out-Null

    New-Item -ItemType Directory -Path "$cacheDir\fake-1.0.0" -Force | Out-Null
    "x" | Set-Content "$cacheDir\fake-1.0.0\a.ydv" -Encoding ASCII
    [void][IdeQpkAdvHarness]::Click($h, 462) # Cache clean cancel
    Answer-Confirm $idePid "Confirm QPK Cache Clean" $false
    Wait-Out $h "Cancelled by user: cache clean" | Out-Null
    Assert-True (Test-Path "$cacheDir\fake-1.0.0\a.ydv") "Cache deleted despite Cancel!"

    [void][IdeQpkAdvHarness]::Click($h, 462) # Cache clean confirm
    Answer-Confirm $idePid "Confirm QPK Cache Clean" $true
    Wait-Out $h "Cache cleaned" | Out-Null
    Wait-CtrlContains $h 444 "ok (rc=0)" | Out-Null
    Assert-True (-not (Test-Path "$cacheDir\fake-1.0.0\a.ydv")) "Cache entry not removed!"
    Write-Host "PASS A11_CACHE_CLEAN_MISSING_CANCEL_CONFIRM"

    # A12: missing package in empty directory
    [IdeQpkAdvHarness]::SetCtrl($h, 430, $emptyWs)
    [IdeQpkAdvHarness]::SetCtrl($h, 450, "pub1")
    [IdeQpkAdvHarness]::SetCtrl($h, 451, "")
    [IdeQpkAdvHarness]::SetCtrl($h, 452, "")
    [void][IdeQpkAdvHarness]::Click($h, 456) # Sign missing qadav.pkg -> rc=2
    Wait-Out $h "Missing qadav.pkg" | Out-Null
    Wait-CtrlContains $h 444 "failed (rc=2)" | Out-Null
    [void][IdeQpkAdvHarness]::Click($h, 457) # Publish missing qadav.pkg -> rc=2
    Wait-Out $h "Missing qadav.pkg" | Out-Null
    Wait-CtrlContains $h 444 "failed (rc=2)" | Out-Null
    Write-Host "PASS A12_MISSING_PKG_ERRORS"

    # Close IDE cleanly & verify handle accounting + secret redaction + zero leftover ready files
    Stop-Ide $ide
    $ide = $null

    $soRaw = if (Test-Path $so) { Get-Content $so -Raw } else { "" }
    $seRaw = if (Test-Path $se) { Get-Content $se -Raw } else { "" }
    $allSeen = ($seenOutTexts -join "`n") + "`n" + $soRaw + "`n" + $seRaw
    Assert-True (-not $allSeen.Contains($privHex1)) "SECRET LEAK: private key hex exposed!"
    Assert-True (-not $allSeen.Contains($secretTok)) "SECRET LEAK: bearer token exposed!"
    Assert-True (-not $allSeen.Contains($wrongTok)) "SECRET LEAK: wrong token exposed!"
    Assert-True (-not $allSeen.Contains("seckey=")) "SECRET LEAK: seckey= exposed!"
    Write-Host "PASS A13_SECRET_AND_PRIVKEY_REDACTION"

    $kvQ = Parse-LastKv $so "IDE_QPK_RESULT"
    $kvS = Parse-LastKv $so "IDE_SRV_RESULT"
    Assert-True ($kvQ["h_open"] -eq $kvQ["h_close"] -and [int64]$kvQ["h_open"] -gt 0) "QPK handle leak: $($kvQ["h_open"])/$($kvQ["h_close"])"
    Assert-True ($kvS["h_open"] -eq $kvS["h_close"] -and [int64]$kvS["h_open"] -gt 0) "SRV handle leak: $($kvS["h_open"])/$($kvS["h_close"])"
    Assert-True ([int64]$kvS["dup_rejects"] -ge 1) "Expected dup_rejects>=1, got $($kvS["dup_rejects"])"
    $leftReady = @(Get-ChildItem (Join-Path $repoRoot "bin") -Filter "_qpk_srv_*.ready" -ErrorAction SilentlyContinue)
    Assert-True ($leftReady.Count -eq 0) "Leftover ready files: $($leftReady.Count)"
    Write-Host ("PASS A14_HANDLES_AND_DUP_GUARD qpk_jobs={0} qpk_h={1}/{2} srv_runs={3} srv_h={4}/{5} dup_rejects={6}" -f $kvQ["jobs_done"], $kvQ["h_open"], $kvQ["h_close"], $kvS["runs_done"], $kvS["h_open"], $kvS["h_close"], $kvS["dup_rejects"])

    Write-Host "IDE_QPK_ADV_TESTS_RC=0"
    exit 0
} finally {
    if ($null -ne $busyListener) { try { $busyListener.Stop() } catch {} }
    Stop-Ide $ide
    Remove-Item $ws, $emptyWs, $so, $se -Recurse -Force -ErrorAction SilentlyContinue
    Get-ChildItem (Join-Path $repoRoot "bin") -Filter "_qpk_srv_*.ready" -ErrorAction SilentlyContinue | Remove-Item -Force -ErrorAction SilentlyContinue
    Pop-Location
}
