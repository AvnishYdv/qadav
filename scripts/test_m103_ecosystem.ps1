$ErrorActionPreference = 'Stop'
$Root = (Get-Item $PSScriptRoot).Parent.FullName
$Compiler = Join-Path $Root 'bin\qyn_native.exe'
$InternalDir = Join-Path $Root 'internal\qadav_native'
$TmpDir = Join-Path $Root 'tmp_m103_tests'
New-Item -ItemType Directory -Force -Path $TmpDir | Out-Null

$passed = 0
$failed = 0

function Run-Case($Name, [scriptblock]$Body) {
    try {
        & $Body
        Write-Host "[PASS] $Name"
        $script:passed++
    } catch {
        Write-Host "[FAIL] $Name : $_"
        $script:failed++
    }
}

# TEST 1: Linux ELF64 Binary Generation & Structural Verification
Run-Case "M103 TEST 1: ELF64 emitter generates valid ET_EXEC x86-64 binary (Linux exec unverified)" {
    $elfOut = (Join-Path $TmpDir 'm103.elf').Replace('\', '\\')
    $src = @"
import elf_emitter;
process main() -> int64 {
    int64 code = VirtualAlloc(0, 256, 12288, 4);
    int64 clen = elf_emit_sys_exit_stub(code, 0, 42);
    int64 rc = elf_write_exe(code, clen, 0, 0, 0, "$elfOut");
    when rc != 0 { yield 1; }
    yield 0;
}
"@
    $f = Join-Path $TmpDir 't1_elf.ydv'; Set-Content $f $src -Encoding UTF8
    $e = Join-Path $TmpDir 't1_elf.exe'
    & $Compiler $f -I $InternalDir -o $e | Out-Null; if ($LASTEXITCODE -ne 0) { throw "build rc=$LASTEXITCODE" }
    & $e | Out-Null; if ($LASTEXITCODE -ne 0) { throw "run rc=$LASTEXITCODE" }
    $bytes = [IO.File]::ReadAllBytes((Join-Path $TmpDir 'm103.elf'))
    # Verify 0x7F 'E' 'L' 'F', EI_CLASS=2, e_type=2, e_machine=62, e_entry=0x401000, syscall=0F 05 at 0x100A
    if ($bytes[0] -ne 0x7F -or $bytes[1] -ne 69 -or $bytes[2] -ne 76 -or $bytes[3] -ne 70) { throw "bad ELF magic" }
    if ($bytes[4] -ne 2 -or $bytes[16] -ne 2 -or $bytes[18] -ne 62) { throw "bad ELF64/ET_EXEC/x86_64" }
    if ($bytes[4096] -ne 0xBF -or $bytes[4097] -ne 42 -or $bytes[4106] -ne 0x0F -or $bytes[4107] -ne 0x05) { throw "bad x86_64 sys_exit stub" }
}

# TEST 2: macOS Mach-O 64 Binary Generation & Structural Verification
Run-Case "M103 TEST 2: Mach-O 64 emitter generates valid MH_EXECUTE binary (macOS exec blocked)" {
    $machoOut = (Join-Path $TmpDir 'm103.macho').Replace('\', '\\')
    $src = @"
import macho_emitter;
process main() -> int64 {
    int64 code = VirtualAlloc(0, 64, 12288, 4);
    pe_set_byte(code, 0, 195);
    int64 rc = macho_write_exe(code, 1, "$machoOut");
    when rc != 0 { yield 1; }
    yield 0;
}
"@
    $f = Join-Path $TmpDir 't2_macho.ydv'; Set-Content $f $src -Encoding UTF8
    $e = Join-Path $TmpDir 't2_macho.exe'
    & $Compiler $f -I $InternalDir -o $e | Out-Null; if ($LASTEXITCODE -ne 0) { throw "build rc=$LASTEXITCODE" }
    & $e | Out-Null; if ($LASTEXITCODE -ne 0) { throw "run rc=$LASTEXITCODE" }
    $bytes = [IO.File]::ReadAllBytes((Join-Path $TmpDir 'm103.macho'))
    $magic = [BitConverter]::ToUInt32($bytes, 0)
    $cputype = [BitConverter]::ToUInt32($bytes, 4)
    $filetype = [BitConverter]::ToUInt32($bytes, 12)
    if ($magic -ne 4277009103 -or $cputype -ne 16777223 -or $filetype -ne 2) { throw "bad Mach-O header: $magic $cputype $filetype" }
}

# TEST 3: Real JSON-RPC 2.0 LSP Server Communication (bin/qadav_lsp.exe)
Run-Case "M103 TEST 3: Real JSON-RPC 2.0 LSP (init, diagnostics, symbols, completion, hover, def, shutdown)" {
    $lspExe = Join-Path $Root 'bin\qadav_lsp.exe'
    function Frame($json) {
        $b = [Text.Encoding]::UTF8.GetByteCount($json)
        return "Content-Length: $b`r`n`r`n$json"
    }
    $m1 = Frame '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"processId":1}}'
    $m2 = Frame '{"jsonrpc":"2.0","method":"textDocument/didOpen","params":{"textDocument":{"uri":"file:///a.ydv","text":"process bad( { yield 1; }"}}}'
    $m3 = Frame '{"jsonrpc":"2.0","method":"textDocument/didChange","params":{"textDocument":{"uri":"file:///a.ydv"},"contentChanges":[{"text":"record Pt { x = int64 . }\nprocess add(int64 a, int64 b) -> int64 { yield a + b . }\nprocess main() -> int64 { yield add(1, 2) . }\n"}]}}'
    $m4 = Frame '{"jsonrpc":"2.0","id":2,"method":"textDocument/documentSymbol","params":{"textDocument":{"uri":"file:///a.ydv"}}}'
    $m5 = Frame '{"jsonrpc":"2.0","id":3,"method":"textDocument/completion","params":{"textDocument":{"uri":"file:///a.ydv"}}}'
    $m6 = Frame '{"jsonrpc":"2.0","id":4,"method":"textDocument/hover","params":{"textDocument":{"uri":"file:///a.ydv"}}}'
    $m7 = Frame '{"jsonrpc":"2.0","id":5,"method":"textDocument/definition","params":{"textDocument":{"uri":"file:///a.ydv"}}}'
    $m8 = Frame '{"jsonrpc":"2.0","id":6,"method":"shutdown","params":{}}'
    $m9 = Frame '{"jsonrpc":"2.0","method":"exit"}'
    $payload = $m1 + $m2 + $m3 + $m4 + $m5 + $m6 + $m7 + $m8 + $m9

    $psi = [System.Diagnostics.ProcessStartInfo]::new($lspExe)
    $psi.WorkingDirectory = $Root
    $psi.RedirectStandardInput = $true
    $psi.RedirectStandardOutput = $true
    $psi.UseShellExecute = $false
    $p = [System.Diagnostics.Process]::Start($psi)
    $p.StandardInput.Write($payload)
    $p.StandardInput.Close()
    $out = $p.StandardOutput.ReadToEnd()
    $p.WaitForExit(10000) | Out-Null
    if ($p.ExitCode -ne 0) { throw "lsp exit=$($p.ExitCode)" }
    if ($out -notmatch '"hoverProvider":true') { throw "missing initialize capabilities" }
    if ($out -notmatch 'Qadav compiler check failed') { throw "missing real error diagnostic on malformed code" }
    if ($out -notmatch '"diagnostics":\[\]') { throw "missing clean diagnostics after fix" }
    if ($out -notmatch '"name":"Pt"' -or $out -notmatch '"name":"add"') { throw "missing documentSymbol Pt/add" }
    if ($out -notmatch '"label":"add"') { throw "missing completion add" }
    if ($out -notmatch '3 indexed symbols') { throw "missing hover symbol count" }
    if ($out -notmatch '"id":6,"result":null') { throw "missing shutdown result" }
}

# TEST 4: Debugger & .qdbg Source-Symbol Map (bin/qadav_dbg.exe)
Run-Case "M103 TEST 4: qadav_dbg.exe generates .qdbg map and catches Array OOB trap (99)" {
    $dbgSrc = Join-Path $TmpDir 'dbg_oob.ydv'
    $dbgExe = Join-Path $TmpDir 'dbg_oob.exe'
    Set-Content $dbgSrc "process helper() -> int64 { yield 1 . }`nprocess main() -> int64 { array<int64> a = [1, 2] . yield a[5] . }`n" -Encoding UTF8
    & $Compiler $dbgSrc -o $dbgExe | Out-Null; if ($LASTEXITCODE -ne 0) { throw "build rc=$LASTEXITCODE" }
    Push-Location $TmpDir
    try {
        $dbgOut = (& (Join-Path $Root 'bin\qadav_dbg.exe') $dbgSrc $dbgExe | Out-String)
        if ($LASTEXITCODE -ne 0) { throw "dbg rc=$LASTEXITCODE" }
        if ($dbgOut -notmatch 'symbols=2' -or $dbgOut -notmatch 'exit_code=99' -or $dbgOut -notmatch 'ARRAY_BOUNDS_OOB') {
            throw "unexpected dbg output: $dbgOut"
        }
        $qdbg = Get-Content (Join-Path $TmpDir 'qadav_debug.qdbg') -Raw
        if ($qdbg -notmatch 'PROC line=1 name=helper' -or $qdbg -notmatch 'PROC line=2 name=main') {
            throw "missing .qdbg symbol lines: $qdbg"
        }
    } finally { Pop-Location }
}

# TEST 5: Offline Package Manager (bin/qpk.exe init/lock/verify + tamper detection)
Run-Case "M103 TEST 5: Offline qpk.exe init, lock, verify & tamper detection" {
    $pkgDir = Join-Path $TmpDir 'pkg_test'
    New-Item -ItemType Directory -Force -Path $pkgDir | Out-Null
    $qpkExe = Join-Path $Root 'bin\qpk.exe'
    Push-Location $pkgDir
    try {
        & $qpkExe init demo_app | Out-Null; if ($LASTEXITCODE -ne 0) { throw "init rc=$LASTEXITCODE" }
        if (-not (Test-Path 'qadav.pkg') -or -not (Test-Path 'src\main.ydv')) { throw "missing scaffold files" }
        & $qpkExe lock | Out-Null; if ($LASTEXITCODE -ne 0) { throw "lock rc=$LASTEXITCODE" }
        if (-not (Test-Path 'qadav.lock')) { throw "missing qadav.lock" }
        & $qpkExe verify | Out-Null; if ($LASTEXITCODE -ne 0) { throw "verify rc=$LASTEXITCODE" }
        Add-Content 'src\main.ydv' "// tampered"
        & $qpkExe verify | Out-Null; if ($LASTEXITCODE -ne 1) { throw "expected tamper rc=1, got $LASTEXITCODE" }
    } finally { Pop-Location }
}

# TEST 6: Unified Developer CLI (bin/qyn_cli.exe) & VS Code Extension Syntax Check
Run-Case "M103 TEST 6: Unified qyn_cli.exe (doctor/check/build/run) + VS Code extension check" {
    $qcli = Join-Path $Root 'bin\qyn_cli.exe'
    $docOut = (& $qcli doctor | Out-String)
    if ($LASTEXITCODE -ne 0 -or $docOut -notmatch 'Win64 PE32\+ VERIFIED') { throw "doctor failed: $docOut" }
    $app = Join-Path $TmpDir 'cli_app.ydv'
    Set-Content $app "process main() -> int64 { yield 0 . }`n" -Encoding UTF8
    Push-Location $Root
    try {
        & $qcli check $app | Out-Null; if ($LASTEXITCODE -ne 0) { throw "check rc=$LASTEXITCODE" }
        & $qcli build $app | Out-Null; if ($LASTEXITCODE -ne 0) { throw "build rc=$LASTEXITCODE" }
        & $qcli run $app | Out-Null; if ($LASTEXITCODE -ne 0) { throw "run rc=$LASTEXITCODE" }
        Remove-Item (Join-Path $Root 'qyn_out.exe'), (Join-Path $Root 'qyn_out.exe.obj') -ErrorAction SilentlyContinue
    } finally { Pop-Location }
    $node = Get-Command node -ErrorAction SilentlyContinue
    if ($node) {
        & node -c (Join-Path $Root 'editors\vscode\src\extension.js') | Out-Null
        if ($LASTEXITCODE -ne 0) { throw "extension.js syntax error" }
    }
}

Remove-Item -Recurse -Force $TmpDir -ErrorAction SilentlyContinue
Write-Host "M103 Ecosystem Summary: passed=$passed failed=$failed"
if ($failed -gt 0) { exit 1 }
exit 0
