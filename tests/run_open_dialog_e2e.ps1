<#
.SYNOPSIS
  Reproducible PID-scoped native Win32 GetOpenFileNameW E2E test harness for ECO-04.
.USAGE
  powershell -ExecutionPolicy Bypass -File tests\run_open_dialog_e2e.ps1
.EXPECTED OUTPUT
  - Mode 1 (--mode-select):    E2E_SEL_OK ... bytes=36 u16=14 hi=55357 lo=56960 rt=36 (EXIT=0)
  - Mode 2 (--mode-cancel):    E2E_CANCEL ok=0 cde=0 (EXIT=0)
  - Mode 3 (--mode-err):       E2E_WRAPPER_ERR ok=0 cde=-1 (EXIT=0, wrapper validation only)
  - Mode 4 (--mode-native-err): E2E_NATIVE_ERR ok=0 cde=1 (EXIT=0, genuine CDERR_STRUCTSIZE)
  - OPEN_DIALOG_E2E_RC=0
.SAFETY
  Strictly matches dialogs by BOTH owning process ID (GetWindowThreadProcessId == $p.Id)
  AND exact window title, with bounded timeouts and deterministic cleanup in finally{}.
#>
param(
    [int]$DialogTimeoutMs = 7500,
    [int]$ProcTimeoutMs = 8000
)
$ErrorActionPreference = "Stop"

Add-Type @"
using System;
using System.Collections.Generic;
using System.Runtime.InteropServices;
using System.Text;
public class QadavDlgE2E {
    public delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumWindowsProc cb, IntPtr lParam);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint pid);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr hWnd);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetClassNameW(IntPtr hWnd, StringBuilder sb, int max);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowTextW(IntPtr hWnd, StringBuilder sb, int max);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr FindWindowExW(IntPtr parent, IntPtr after, string cls, string title);
    [DllImport("user32.dll")] public static extern IntPtr GetDlgItem(IntPtr hDlg, int nID);
    [DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern IntPtr SendMessageW(IntPtr hWnd, uint Msg, IntPtr wParam, string lParam);
    [DllImport("user32.dll")] public static extern bool PostMessageW(IntPtr hWnd, uint Msg, IntPtr wParam, IntPtr lParam);

    public static IntPtr FindDialogForPid(uint targetPid, string exactTitle) {
        IntPtr found = IntPtr.Zero;
        EnumWindows((h, l) => {
            uint pid; GetWindowThreadProcessId(h, out pid);
            if (pid == targetPid && IsWindowVisible(h)) {
                var cls = new StringBuilder(64); GetClassNameW(h, cls, 64);
                if (cls.ToString() == "#32770") {
                    var ttl = new StringBuilder(256); GetWindowTextW(h, ttl, 256);
                    if (ttl.ToString() == exactTitle) { found = h; return false; }
                }
            }
            return true;
        }, IntPtr.Zero);
        return found;
    }

    public static IntPtr FindFilenameEdit(IntPtr dlg) {
        IntPtr cbe = FindWindowExW(dlg, IntPtr.Zero, "ComboBoxEx32", null);
        if (cbe != IntPtr.Zero) {
            IntPtr cb = FindWindowExW(cbe, IntPtr.Zero, "ComboBox", null);
            if (cb != IntPtr.Zero) {
                IntPtr ed = FindWindowExW(cb, IntPtr.Zero, "Edit", null);
                if (ed != IntPtr.Zero) return ed;
            }
        }
        return GetDlgItem(dlg, 1148);
    }
}
"@

$repoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$exePath  = Join-Path $repoRoot "bin\_qadav_dlg_e2e.exe"
$objPath  = "$exePath.obj"
$hindiEmojiName = "_" + [char]0x0928 + [char]0x092E + [char]0x0938 + [char]0x094D + [char]0x0924 + [char]0x0947 + "_" + [char]::ConvertFromUtf32(0x1F680) + ".txt"
$testFile = Join-Path $repoRoot ("bin\" + $hindiEmojiName)
$testText = [char]0x0928 + [char]0x092E + [char]0x0938 + [char]0x094D + [char]0x0924 + [char]0x0947 + " " + [char]0x092D + [char]0x093E + [char]0x0930 + [char]0x0924 + " " + [char]::ConvertFromUtf32(0x1F680)

$activeProcs = @()
try {
    & (Join-Path $repoRoot "bin\qyn_cli.exe") build (Join-Path $repoRoot "tests\test_open_dialog_e2e.ydv") -o $exePath
    if ($LASTEXITCODE -ne 0) { throw "Build failed (exit=$LASTEXITCODE)" }

    [System.IO.File]::WriteAllText($testFile, $testText, (New-Object System.Text.UTF8Encoding($false)))
    $fbytes = (Get-Item $testFile).Length
    if ($fbytes -ne 36) { throw "Unexpected test fixture size: $fbytes" }

    function Start-Mode([string]$arg) {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $exePath
        $psi.Arguments = $arg
        $psi.RedirectStandardOutput = $true
        $psi.UseShellExecute = $false
        $proc = [System.Diagnostics.Process]::Start($psi)
        $script:activeProcs += $proc
        return $proc
    }

    function Wait-Dialog([System.Diagnostics.Process]$proc, [string]$title) {
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        while ($sw.ElapsedMilliseconds -lt $DialogTimeoutMs) {
            if ($proc.HasExited) { return [IntPtr]::Zero }
            $hd = [QadavDlgE2E]::FindDialogForPid([uint32]$proc.Id, $title)
            if ($hd -ne [IntPtr]::Zero) { return $hd }
            Start-Sleep -Milliseconds 100
        }
        return [IntPtr]::Zero
    }

    # Mode 1: Successful Hindi + Emoji filename selection via real GetOpenFileNameW
    $p1 = Start-Mode "--mode-select"
    $h1 = Wait-Dialog $p1 "Qadav E2E Open Select"
    if ($h1 -eq [IntPtr]::Zero) { throw "Mode 1 dialog not found for PID $($p1.Id)" }
    Start-Sleep -Milliseconds 300
    $ed = [QadavDlgE2E]::FindFilenameEdit($h1)
    if ($ed -eq [IntPtr]::Zero) { throw "Filename Edit control not found inside dialog" }
    [QadavDlgE2E]::SendMessageW($ed, 0x000C, [IntPtr]::Zero, $testFile) | Out-Null # WM_SETTEXT
    Start-Sleep -Milliseconds 150
    [QadavDlgE2E]::PostMessageW($h1, 0x0111, [IntPtr]1, [IntPtr]::Zero) | Out-Null # IDOK
    if (-not $p1.WaitForExit($ProcTimeoutMs)) { $p1.Kill(); throw "Mode 1 timed out" }
    $out1 = ($p1.StandardOutput.ReadToEnd() -replace "`r?`n", " ").Trim()
    Write-Output "MODE_SELECT exit=$($p1.ExitCode) | $out1"
    if ($p1.ExitCode -ne 0) { throw "Mode 1 failed (exit=$($p1.ExitCode))" }

    # Mode 2: User cancellation via IDCANCEL
    $p2 = Start-Mode "--mode-cancel"
    $h2 = Wait-Dialog $p2 "Qadav E2E Open Cancel"
    if ($h2 -eq [IntPtr]::Zero) { throw "Mode 2 dialog not found for PID $($p2.Id)" }
    Start-Sleep -Milliseconds 200
    [QadavDlgE2E]::PostMessageW($h2, 0x0111, [IntPtr]2, [IntPtr]::Zero) | Out-Null # IDCANCEL
    if (-not $p2.WaitForExit($ProcTimeoutMs)) { $p2.Kill(); throw "Mode 2 timed out" }
    $out2 = ($p2.StandardOutput.ReadToEnd() -replace "`r?`n", " ").Trim()
    Write-Output "MODE_CANCEL exit=$($p2.ExitCode) | $out2"
    if ($p2.ExitCode -ne 0) { throw "Mode 2 failed (exit=$($p2.ExitCode))" }

    # Mode 3: Wrapper invalid-argument validation (NOT a native CommDlgExtendedError)
    $p3 = Start-Mode "--mode-err"
    if (-not $p3.WaitForExit($ProcTimeoutMs)) { $p3.Kill(); throw "Mode 3 timed out" }
    $out3 = ($p3.StandardOutput.ReadToEnd() -replace "`r?`n", " ").Trim()
    Write-Output "MODE_WRAPPER_ERR exit=$($p3.ExitCode) | $out3"
    if ($p3.ExitCode -ne 0) { throw "Mode 3 failed (exit=$($p3.ExitCode))" }

    # Mode 4: Genuine native comdlg32.dll CommDlgExtendedError (CDERR_STRUCTSIZE = 1)
    $p4 = Start-Mode "--mode-native-err"
    if (-not $p4.WaitForExit($ProcTimeoutMs)) { $p4.Kill(); throw "Mode 4 timed out" }
    $out4 = ($p4.StandardOutput.ReadToEnd() -replace "`r?`n", " ").Trim()
    Write-Output "MODE_NATIVE_ERR exit=$($p4.ExitCode) | $out4"
    if ($p4.ExitCode -ne 0) { throw "Mode 4 failed (exit=$($p4.ExitCode))" }

    Write-Output "OPEN_DIALOG_E2E_RC=0"
}
finally {
    foreach ($pr in $activeProcs) {
        try { if ($null -ne $pr -and -not $pr.HasExited) { $pr.Kill() } } catch {}
    }
    Remove-Item -LiteralPath $testFile, $exePath, $objPath -Force -ErrorAction SilentlyContinue
}
