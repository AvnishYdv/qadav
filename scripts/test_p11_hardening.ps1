$ErrorActionPreference = "Stop"
$rootDir = Split-Path -Parent (Split-Path -Parent $MyInvocation.MyCommand.Path)
Set-Location $rootDir

$qyn = Join-Path $rootDir "bin\qyn_native.exe"
$tmpDir = Join-Path $rootDir "TMP\p11_hardening"
if (Test-Path $tmpDir) { Remove-Item $tmpDir -Recurse -Force }
New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null

$utf8Bom = New-Object System.Text.UTF8Encoding($true)
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$passed = 0
$failed = 0

function Assert-Test($name, $cond, $detail) {
    if ($cond) {
        Write-Host ("  [PASS] {0}: {1}" -f $name, $detail) -ForegroundColor Green
        $script:passed++
    } else {
        Write-Host ("  [FAIL] {0}: {1}" -f $name, $detail) -ForegroundColor Red
        $script:failed++
    }
}

Write-Host "=== P11 HARDENING SUITE (Stages B-G) ===" -ForegroundColor Cyan

# 1. Concurrency stress (1M atomics 2T/4T + MPMC ring-buffer + timeout)
$concExe = Join-Path $tmpDir "p11_conc.exe"
& $qyn "examples\p11_concurrency_stress.ydv" -o $concExe
Assert-Test "B1_Compile_Conc" ($LASTEXITCODE -eq 0) "exit=$LASTEXITCODE"
$concOut = (& $concExe) -join " | "
$concRc = $LASTEXITCODE
Assert-Test "B1_Run_Conc" ($concRc -eq 0) "exit=$concRc out=$concOut"

# 2. Machine code byte verification on p11_conc.exe .text (512..524799)
$peBytes = [System.IO.File]::ReadAllBytes($concExe)
function Find-Bytes($hay, $pat) {
    for ($i = 512; $i -lt 524800 - $pat.Length; $i++) {
        $ok = $true
        for ($j = 0; $j -lt $pat.Length; $j++) {
            if ($hay[$i + $j] -ne $pat[$j]) { $ok = $false; break }
        }
        if ($ok) { return $i }
    }
    return -1
}
$offXadd = Find-Bytes $peBytes @(0xF0, 0x48, 0x0F, 0xC1, 0x01)
$offCmpx = Find-Bytes $peBytes @(0xF0, 0x4C, 0x0F, 0xB1, 0x01)
$offPause = Find-Bytes $peBytes @(0xF3, 0x90, 0xC3)
Assert-Test "E1_LOCK_XADD_Bytes" ($offXadd -ge 512) ("offset=$offXadd (F0 48 0F C1 01)")
Assert-Test "E1_LOCK_CMPXCHG_Bytes" ($offCmpx -ge 512) ("offset=$offCmpx (F0 4C 0F B1 01)")
Assert-Test "E1_PAUSE_Bytes" ($offPause -ge 512) ("offset=$offPause (F3 90 C3)")

# 3. UTF-8 & Stdlib String
$utf8Exe = Join-Path $tmpDir "p11_utf8.exe"
& $qyn "examples\p11_utf8_stdlib_test.ydv" -o $utf8Exe
Assert-Test "C1_Compile_UTF8" ($LASTEXITCODE -eq 0) "exit=$LASTEXITCODE"
$utf8Out = (& $utf8Exe) -join " | "
$utf8Rc = $LASTEXITCODE
Assert-Test "C1_Run_UTF8" ($utf8Rc -eq 0) "exit=$utf8Rc out=$utf8Out"

# 4. Nested cycle break/continue
$loopExe = Join-Path $tmpDir "p11_loop.exe"
& $qyn "examples\p11_loop_ctrl_test.ydv" -o $loopExe
Assert-Test "G1_Compile_LoopCtrl" ($LASTEXITCODE -eq 0) "exit=$LASTEXITCODE"
$loopOut = (& $loopExe) -join " | "
$loopRc = $LASTEXITCODE
Assert-Test "G1_Run_LoopCtrl" ($loopRc -eq 0) "exit=$loopRc out=$loopOut"

# 5. fn_addr edge cases (multiple + forward)
$fnExe = Join-Path $tmpDir "p11_fnaddr.exe"
& $qyn "examples\p11_fn_addr_edge.ydv" -o $fnExe
Assert-Test "E2_Compile_FnAddr" ($LASTEXITCODE -eq 0) "exit=$LASTEXITCODE"
$fnOut = (& $fnExe) -join " | "
$fnRc = $LASTEXITCODE
Assert-Test "E2_Run_FnAddr" ($fnRc -eq 0) "exit=$fnRc out=$fnOut"

# 6. Negative diagnostics: unimplemented extern, break outside loop, invalid fn_addr
$prevEap = $ErrorActionPreference
$ErrorActionPreference = "Continue"
$neg1 = Join-Path $tmpDir "neg_ext.ydv"
[System.IO.File]::WriteAllText($neg1, "declare i64 @nonexistent_extern_xyz()`nprocess main⦅⦆ → int64 ⟦ yield nonexistent_extern_xyz⦅⦆ · ⟧", $utf8NoBom)
$null = & $qyn $neg1 -o (Join-Path $tmpDir "neg1.exe") 2>&1
Assert-Test "D1_Neg_UnimplExtern" ($LASTEXITCODE -ne 0) "exit=$LASTEXITCODE (expected non-zero)"

$neg2 = Join-Path $tmpDir "neg_brk.ydv"
[System.IO.File]::WriteAllText($neg2, "process main⦅⦆ → int64 ⟦ break · yield 0 · ⟧", $utf8NoBom)
$null = & $qyn $neg2 -o (Join-Path $tmpDir "neg2.exe") 2>&1
Assert-Test "D2_Neg_BreakOutsideLoop" ($LASTEXITCODE -ne 0) "exit=$LASTEXITCODE (expected non-zero)"

$neg3 = Join-Path $tmpDir "neg_fna.ydv"
[System.IO.File]::WriteAllText($neg3, "process main⦅⦆ → int64 ⟦ yield fn_addr⦅no_such_symbol_xyz⦆ · ⟧", $utf8NoBom)
$null = & $qyn $neg3 -o (Join-Path $tmpDir "neg3.exe") 2>&1
Assert-Test "E2_Neg_InvalidFnAddr" ($LASTEXITCODE -ne 0) "exit=$LASTEXITCODE (expected non-zero)"
$ErrorActionPreference = $prevEap

# 7. Native -I <dir> module resolution
$incDir = Join-Path $tmpDir "inc_sub"
New-Item -ItemType Directory -Path $incDir -Force | Out-Null
[System.IO.File]::WriteAllText((Join-Path $incDir "p11_mod_helper.ydv"), "process mod_magic⦅int64 x⦆ → int64 ⟦ yield x ⊗ 7 ⊕ 3 · ⟧", $utf8NoBom)
$modCaller = Join-Path $tmpDir "p11_mod_caller.ydv"
[System.IO.File]::WriteAllText($modCaller, "import p11_mod_helper`nprocess main⦅⦆ → int64 ⟦ yield mod_magic⦅6⦆ · ⟧", $utf8NoBom)
$modExe = Join-Path $tmpDir "p11_mod_caller.exe"
& $qyn $modCaller -I $incDir -o $modExe
Assert-Test "F1_Compile_DashI" ($LASTEXITCODE -eq 0) "exit=$LASTEXITCODE"
if (Test-Path $modExe) {
    & $modExe
    Assert-Test "F1_Run_DashI" ($LASTEXITCODE -eq 45) "exit=$LASTEXITCODE (expected 45)"
} else {
    Assert-Test "F1_Run_DashI" $false "exe missing"
}

# 8. IPC Adversarial: Child non-zero exit (77) + early pipe close (no hang)
$ipcChild = Join-Path $tmpDir "ipc_adv_child.ydv"
[System.IO.File]::WriteAllText($ipcChild, "declare void @ExitProcess(i64)`nprocess main⦅⦆ → int64 ⟦ ExitProcess⦅77⦆ · yield 0 · ⟧", $utf8NoBom)
$ipcChildExe = Join-Path $tmpDir "ipc_adv_child.exe"
& $qyn $ipcChild -o $ipcChildExe
Assert-Test "E3_Compile_AdvChild" ($LASTEXITCODE -eq 0) "exit=$LASTEXITCODE"

$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $ipcChildExe
$psi.RedirectStandardOutput = $true
$psi.UseShellExecute = $false
$proc = [System.Diagnostics.Process]::Start($psi)
$outData = $proc.StandardOutput.ReadToEnd()
$exited = $proc.WaitForExit(3000)
Assert-Test "E3_IPC_EarlyClose_NonZeroExit" ($exited -and $proc.ExitCode -eq 77 -and $outData.Length -eq 0) ("exited=$exited code=$($proc.ExitCode) bytes=$($outData.Length)")

Remove-Item $tmpDir -Recurse -Force -ErrorAction SilentlyContinue
Write-Host ("=== P11 HARDENING SUMMARY: {0} PASSED, {1} FAILED ===" -f $passed, $failed) -ForegroundColor Cyan
if ($failed -gt 0) { exit 1 }
exit 0
