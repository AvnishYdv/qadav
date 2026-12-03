$ErrorActionPreference = "Stop"
$Root = (Get-Item $PSScriptRoot).Parent.FullName
$Compiler = Join-Path $Root "bin\qyn_native.exe"
$StdlibDir = Join-Path $Root "stdlib"
$InternalDir = Join-Path $Root "internal\qadav_native"
$TmpDir = Join-Path $Root "tmp_m115_audit"
New-Item -ItemType Directory -Force -Path $TmpDir | Out-Null

$passed = 0
$failed = 0

Write-Host "=== M115 v1.0 Independent Release Audit ==="
Write-Host "Env: OS=$([System.Environment]::OSVersion.VersionString) Arch=$([System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture) Compiler=$Compiler"
$compHash = (Get-FileHash $Compiler -Algorithm SHA256).Hash
Write-Host "Compiler SHA256: $compHash"

function Run-IrTest {
    param(
        [string]$Name,
        [string]$Code,
        [string]$IncludeDir = $StdlibDir,
        [int]$ExpectedExit = 0
    )
    $src = Join-Path $TmpDir "case.ydv"
    $exe = Join-Path $TmpDir "case.exe"
    [System.IO.File]::WriteAllText($src, $Code, [System.Text.Encoding]::UTF8)

    $prevEap = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    $compileOut = (& $Compiler $src -I $IncludeDir --ir-backend -o $exe 2>&1 | Out-String).Trim()
    $compileRc = $LASTEXITCODE
    $ErrorActionPreference = $prevEap
    if ($compileRc -ne 0 -or -not ($compileOut -match '\[IR-BACKEND\]')) {
        Write-Host "[FAIL] $Name : COMPILE rc=$compileRc out=$compileOut" -ForegroundColor Red
        $script:failed++
        return
    }
    $exeHash = (Get-FileHash $exe -Algorithm SHA256).Hash
    $exeSize = (Get-Item $exe).Length

    $psi = [System.Diagnostics.ProcessStartInfo]::new($exe)
    $psi.WorkingDirectory = $TmpDir
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.UseShellExecute = $false
    $p = [System.Diagnostics.Process]::Start($psi)
    $stdout = $p.StandardOutput.ReadToEnd().Trim()
    $stderr = $p.StandardError.ReadToEnd().Trim()
    $p.WaitForExit(15000) | Out-Null
    $rc = $p.ExitCode

    Remove-Item $src, $exe, "$exe.obj" -Force -ErrorAction SilentlyContinue
    if ($rc -ne $ExpectedExit) {
        Write-Host "[FAIL] $Name : RUN rc=$rc (expected $ExpectedExit) bin_sha256=$exeHash stdout='$stdout' stderr='$stderr'" -ForegroundColor Red
        $script:failed++
    } else {
        Write-Host "  [COMPILE] $compileOut | bin_sha256=$exeHash ($exeSize B)"
        Write-Host "  [RUNTIME] rc=$rc stdout='$stdout' stderr='$stderr'"
        Write-Host "[PASS] $Name" -ForegroundColor Green
        $script:passed++
    }
}

# ==============================================================================
# A. Four Developer Tools (Unified IR Compile + Real Functional Tests + LSP)
# ==============================================================================
$toolsMeta = @(
    @("tools/qyn_cli.ydv", "bin/qyn_cli.exe"),
    @("tools/qadav_lsp.ydv", "bin/qadav_lsp.exe"),
    @("tools/qadav_dbg.ydv", "bin/qadav_dbg.exe"),
    @("tools/qpk_cli.ydv", "bin/qpk.exe")
)
$toolsBuilt = $true
foreach ($pair in $toolsMeta) {
    $srcPath = Join-Path $Root $pair[0]
    $outPath = Join-Path $Root $pair[1]
    $cOut = (& $Compiler $srcPath --ir-backend -I $StdlibDir -o $outPath 2>&1 | Out-String).Trim()
    if ($LASTEXITCODE -ne 0 -or -not ($cOut -match '\[IR-BACKEND\]')) {
        Write-Host "[FAIL] M115-A Tool Compile $($pair[0]) rc=$LASTEXITCODE out=$cOut" -ForegroundColor Red
        $toolsBuilt = $false
    } else {
        $th = (Get-FileHash $outPath -Algorithm SHA256).Hash
        Write-Host "  [TOOL BUILD] $($pair[1]) -> $cOut sha256=$th"
    }
    Remove-Item "$outPath.obj" -Force -ErrorAction SilentlyContinue
}

if (-not $toolsBuilt) {
    $failed++
} else {
    try {
        # 1. qyn_cli functional: doctor, check, build, run
        $qcli = Join-Path $Root "bin\qyn_cli.exe"
        $docOut = (& $qcli doctor 2>&1 | Out-String).Trim()
        if ($LASTEXITCODE -ne 0 -or $docOut -notmatch 'Win64 PE32\+ VERIFIED') { throw "qyn_cli doctor failed rc=$LASTEXITCODE out=$docOut" }
        $cliApp = Join-Path $TmpDir "cli_smoke.ydv"
        Set-Content $cliApp "process main() -> int64 { emit `"CLI_RUN_OK`"; yield 0 . }`n" -Encoding UTF8
        Push-Location $Root
        try {
            $chkOut = (& $qcli check $cliApp 2>&1 | Out-String).Trim(); if ($LASTEXITCODE -ne 0) { throw "qyn_cli check rc=$LASTEXITCODE out=$chkOut" }
            $bldOut = (& $qcli build $cliApp 2>&1 | Out-String).Trim(); if ($LASTEXITCODE -ne 0) { throw "qyn_cli build rc=$LASTEXITCODE out=$bldOut" }
            $runOut = (& $qcli run $cliApp 2>&1 | Out-String).Trim(); if ($LASTEXITCODE -ne 0) { throw "qyn_cli run rc=$LASTEXITCODE out=$runOut" }
            Remove-Item (Join-Path $Root "qyn_out.exe"), (Join-Path $Root "qyn_out.exe.obj") -Force -ErrorAction SilentlyContinue
        } finally { Pop-Location }

        # 2. qadav_lsp JSON-RPC 2.0: initialize, initialized, didOpen (err), didChange (ok), documentSymbol, shutdown, exit
        $lspExe = Join-Path $Root "bin\qadav_lsp.exe"
        function Frame($json) { $b = [Text.Encoding]::UTF8.GetByteCount($json); return "Content-Length: $b`r`n`r`n$json" }
        $payload = (Frame '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"processId":1}}') +
                   (Frame '{"jsonrpc":"2.0","method":"initialized","params":{}}') +
                   (Frame '{"jsonrpc":"2.0","method":"textDocument/didOpen","params":{"textDocument":{"uri":"file:///m115.ydv","text":"process bad( { yield 1; }"}}}') +
                   (Frame '{"jsonrpc":"2.0","method":"textDocument/didChange","params":{"textDocument":{"uri":"file:///m115.ydv"},"contentChanges":[{"text":"process ok_fn() -> int64 { yield 0 . }\n"}]}}') +
                   (Frame '{"jsonrpc":"2.0","id":2,"method":"textDocument/documentSymbol","params":{"textDocument":{"uri":"file:///m115.ydv"}}}') +
                   (Frame '{"jsonrpc":"2.0","id":3,"method":"shutdown","params":{}}') +
                   (Frame '{"jsonrpc":"2.0","method":"exit"}')
        $psi = [System.Diagnostics.ProcessStartInfo]::new($lspExe)
        $psi.WorkingDirectory = $Root
        $psi.RedirectStandardInput = $true
        $psi.RedirectStandardOutput = $true
        $psi.UseShellExecute = $false
        $plsp = [System.Diagnostics.Process]::Start($psi)
        $plsp.StandardInput.Write($payload)
        $plsp.StandardInput.Close()
        $lspOut = $plsp.StandardOutput.ReadToEnd()
        $plsp.WaitForExit(10000) | Out-Null
        if ($plsp.ExitCode -ne 0) { throw "qadav_lsp rc=$($plsp.ExitCode)" }
        if ($lspOut -notmatch '"hoverProvider":true') { throw "LSP missing initialize result" }
        if ($lspOut -notmatch 'Qadav compiler check failed') { throw "LSP missing error diagnostic" }
        if ($lspOut -notmatch '"diagnostics":\[\]') { throw "LSP missing clean diagnostic" }
        if ($lspOut -notmatch '"name":"ok_fn"') { throw "LSP missing documentSymbol ok_fn" }
        if ($lspOut -notmatch '"id":3,"result":null') { throw "LSP missing shutdown null result" }

        # 3. qadav_dbg functional: .qdbg symbol map + OOB trap (99)
        $dbgSrc = Join-Path $TmpDir "dbg_oob.ydv"
        $dbgExe = Join-Path $TmpDir "dbg_oob.exe"
        Set-Content $dbgSrc "process helper() -> int64 { yield 1 . }`nprocess main() -> int64 { array<int64> a = [1, 2] . yield a[5] . }`n" -Encoding UTF8
        & $Compiler $dbgSrc --ir-backend -o $dbgExe | Out-Null; if ($LASTEXITCODE -ne 0) { throw "dbg target build rc=$LASTEXITCODE" }
        Push-Location $TmpDir
        try {
            $dbgOut = (& (Join-Path $Root "bin\qadav_dbg.exe") $dbgSrc $dbgExe 2>&1 | Out-String).Trim()
            if ($LASTEXITCODE -ne 0 -or $dbgOut -notmatch 'exit_code=99' -or $dbgOut -notmatch 'ARRAY_BOUNDS_OOB') {
                throw "qadav_dbg failed rc=$LASTEXITCODE out=$dbgOut"
            }
        } finally { Pop-Location }

        # 4. qpk functional: init, lock, verify (0), tamper -> verify (1)
        $pkgDir = Join-Path $TmpDir "pkg_audit"
        New-Item -ItemType Directory -Force -Path $pkgDir | Out-Null
        $qpkExe = Join-Path $Root "bin\qpk.exe"
        Push-Location $pkgDir
        try {
            & $qpkExe init m115_pkg | Out-Null; if ($LASTEXITCODE -ne 0) { throw "qpk init rc=$LASTEXITCODE" }
            & $qpkExe lock | Out-Null; if ($LASTEXITCODE -ne 0) { throw "qpk lock rc=$LASTEXITCODE" }
            & $qpkExe verify | Out-Null; if ($LASTEXITCODE -ne 0) { throw "qpk verify rc=$LASTEXITCODE" }
            Add-Content "src\main.ydv" "// tamper"
            & $qpkExe verify | Out-Null; if ($LASTEXITCODE -ne 1) { throw "qpk tamper verify expected rc=1 got $LASTEXITCODE" }
        } finally { Pop-Location }

        Write-Host "  [TOOLS FUNCTIONAL] qyn_cli=OK qadav_lsp(JSON-RPC)=OK qadav_dbg(OOB=99)=OK qpk(init/lock/verify/tamper)=OK"
        Write-Host "[PASS] M115-A: All 4 Developer Tools Compiled via Unified IR & Functionally Verified" -ForegroundColor Green
        $passed++
    } catch {
        Write-Host "[FAIL] M115-A: $_" -ForegroundColor Red
        $failed++
    }
}

# ==============================================================================
# B. Real Threading under Unified IR (CreateThread + WaitForSingleObject + GetExitCodeThread + CloseHandle + atomic_add64)
# ==============================================================================
$threadCode = @'
declare i64 @CreateThread(i64, i64, i64, i64, i64, i64)
declare i64 @WaitForSingleObject(i64, i64)
declare i64 @GetExitCodeThread(i64, i64)
declare i64 @CloseHandle(i64)
declare i64 @atomic_add64(i64, i64)
declare i64 @VirtualAlloc(i64, i64, i64, i64)
declare i64 @VirtualFree(i64, i64, i64)
declare void @pe_set_u64(i64, i64, i64)
declare i64 @pe_get_byte(i64, i64)

process worker_fn(int64 arg_ptr) -> int64 {
    int64 cnt_ptr = atomic_add64(arg_ptr, 0);
    int64 i = 0;
    cycle i < 10000 {
        atomic_add64(cnt_ptr, 1);
        i = i + 1;
    }
    yield 77;
}

process main() -> int64 {
    int64 shared_cnt = VirtualAlloc(0, 64, 12288, 4);
    int64 arg = VirtualAlloc(0, 64, 12288, 4);
    int64 tid = VirtualAlloc(0, 64, 12288, 4);
    int64 ec = VirtualAlloc(0, 64, 12288, 4);
    pe_set_u64(arg, 0, shared_cnt);

    int64 h0 = CreateThread(0, 0, fn_addr(worker_fn), arg, 0, tid);
    int64 h1 = CreateThread(0, 0, fn_addr(worker_fn), arg, 0, tid);
    int64 h2 = CreateThread(0, 0, fn_addr(worker_fn), arg, 0, tid);
    int64 h3 = CreateThread(0, 0, fn_addr(worker_fn), arg, 0, tid);
    when h0 == 0 || h1 == 0 || h2 == 0 || h3 == 0 { yield 10; }

    WaitForSingleObject(h0, -1); GetExitCodeThread(h0, ec);
    when pe_get_byte(ec, 0) != 77 { yield 11; }
    CloseHandle(h0);

    WaitForSingleObject(h1, -1); GetExitCodeThread(h1, ec);
    when pe_get_byte(ec, 0) != 77 { yield 12; }
    CloseHandle(h1);

    WaitForSingleObject(h2, -1); GetExitCodeThread(h2, ec);
    when pe_get_byte(ec, 0) != 77 { yield 13; }
    CloseHandle(h2);

    WaitForSingleObject(h3, -1); GetExitCodeThread(h3, ec);
    when pe_get_byte(ec, 0) != 77 { yield 14; }
    CloseHandle(h3);

    int64 total = atomic_add64(shared_cnt, 0);
    VirtualFree(shared_cnt, 0, 32768);
    VirtualFree(arg, 0, 32768);
    VirtualFree(tid, 0, 32768);
    VirtualFree(ec, 0, 32768);

    when total != 40000 { yield 15; }
    emit "M115_THREAD_OK workers=4 exit_code=77 atomic_total=40000";
    yield 0;
}
'@
Run-IrTest "M115-B: Real 4-Thread CreateThread + WaitForSingleObject + GetExitCodeThread + atomic_add64" $threadCode

# ==============================================================================
# C. Memory Safety (AutoHeap Cyclic GC + Corrupt/OOM/UAF/OOB + QRegion + SafeBuffer)
# ==============================================================================
$memCode = @'
import automem;
import memory;

process main() -> int64 {
    // 1. AutoHeap: reachable kept, unreachable + cyclic reclaimed, UAF/DF/OOB/OOM, invalid roots/metadata
    AutoHeap h = am_heap_new(4096);
    int64 roots = VirtualAlloc(0, 64, 12288, 4);

    int64 r_obj = am_alloc(h, 64);
    int64 c1 = am_alloc(h, 64);
    int64 c2 = am_alloc(h, 64);
    am_link(h, c1, c2);
    am_link(h, c2, c1);
    pe_set_u64(roots, 0, r_obj);
    int64 rec = am_gc_collect(h, roots, 1);
    when rec != 2 || h.live_allocs != 1 { yield 10; }

    // Invalid root count (-2) and null root pointer (-3)
    when am_gc_collect(h, roots, -1) != -2 { yield 11; }
    when am_gc_collect(h, 0, 1) != -3 { yield 12; }

    // Manual release + double-free + UAF + OOB + OOM
    when am_release(h, r_obj) != 0 { yield 13; }
    when am_release(h, r_obj) == 0 { yield 14; }
    when am_write_u64(h, r_obj, 0, 99) == 0 { yield 15; }
    int64 oob_obj = am_alloc(h, 16);
    when am_write_u64(h, oob_obj, 64, 1) == 0 { yield 16; }
    when am_alloc(h, 8192) != 0 { yield 17; }
    VirtualFree(roots, 0, 32768);

    // 2. QRegion: alloc, reset, OOM, destroy, double-free (-2), UAF (0)
    QRegion reg = region_new(4096);
    int64 p1 = region_alloc(reg, 64);
    when p1 == 0 || region_live_bytes(reg) != 64 { yield 20; }
    when region_reset(reg) != 0 || region_live_bytes(reg) != 0 { yield 21; }
    when region_alloc(reg, 5000) != 0 { yield 22; }
    when region_destroy(reg) != 0 { yield 23; }
    when region_destroy(reg) != -2 { yield 24; }
    when region_alloc(reg, 16) != 0 { yield 25; }

    // 3. SafeBuffer: set/get, OOB (-1), transfer + UAF (-1 / -2), free + double-free (-2)
    SafeBuffer b1 = sbuf_new(64);
    when sbuf_set_byte(b1, 10, 77) != 0 { yield 30; }
    when sbuf_set_byte(b1, 99, 1) != -1 { yield 31; }
    SafeBuffer b2 = sbuf_transfer(b1);
    when sbuf_get_byte(b1, 10) != -1 { yield 32; }
    when sbuf_free(b1) != -2 { yield 33; }
    when sbuf_get_byte(b2, 10) != 77 { yield 34; }
    when sbuf_free(b2) != 0 { yield 35; }
    when sbuf_free(b2) != -2 { yield 36; }

    emit "M115_MEM_SAFETY_OK gc_reclaimed=2 kept=1 qregion=OK safebuf=OK";
    yield 0;
}
'@
Run-IrTest "M115-C: Memory Safety (AutoHeap GC/Cycles/UAF/DF/OOB/OOM + QRegion + SafeBuffer)" $memCode

# ==============================================================================
# D. Standard Library Independent Unified IR Tests (SHA3-256 KAT, JSON, CSV, Collections)
# ==============================================================================
$sha3Code = @'
import sha3;
process main() -> int64 {
    Sha3Digest d0 = sha3_256_bytes("", 0);
    when d0.w0 != 7410425521722818471 { yield 1; }
    Sha3Digest d0_copy = sha3_256_bytes("", 0);
    Sha3Digest d1 = sha3_256_bytes("abc", 3);
    when d1.w0 != -5609828929081862086 { yield 2; }
    when sha3_ct_compare(d0, d0_copy) != 0 { yield 3; }
    when sha3_ct_compare(d0, d1) != 1 { yield 4; }
    emit "M115_SHA3_KAT_OK empty=PASS abc=PASS ct_cmp=PASS";
    yield 0;
}
'@
Run-IrTest "M115-D1: SHA3-256 FIPS-202 NIST KAT Vectors under Unified IR" $sha3Code $InternalDir

$stdFullCode = @'
import json;
import csv;
import collections_rt;

process main() -> int64 {
    // 1. JSON parse, stringify & malformed rejection
    text doc = "{\"ver\":115,\"ok\":true,\"lang\":\"qadav\"}";
    when json_validate(doc) != 1 { yield 10; }
    when json_get_int(doc, "ver", -1) != 115 { yield 11; }
    when json_get_bool(doc, "ok", -1) != 1 { yield 12; }
    when json_arr_len("[10, 20, 30, 40]") != 4 { yield 13; }
    text ser = json_stringify_kv2("name", "qadav", "score", 100);
    when json_validate(ser) != 1 || json_get_int(ser, "score", 0) != 100 { yield 14; }
    when json_validate("{\"a\":}") != 0 || json_validate("[1,2,]") != 0 || json_validate("\"unclosed") != 0 { yield 15; }

    // 2. CSV parse + StrBuilder row serialization
    text row = "42,-17,99";
    when csv_count_fields(row) != 3 { yield 20; }
    when csv_parse_int_field(row, 0) != 42 { yield 21; }
    when csv_parse_int_field(row, 1) != -17 { yield 22; }
    when csv_parse_int_field(row, 2) != 99 { yield 23; }
    when csv_count_fields("") != 0 { yield 24; }

    // 3. Stack_i64, Queue_i64, Option_i64 (Some & None)
    Stack_i64 st = stack_new(8);
    stack_push(st, 10);
    stack_push(st, 32);
    int64 s_sum = 0;
    match stack_pop(st) { | Some(x) => { s_sum = s_sum + x; } | None => { yield 30; } }
    match stack_pop(st) { | Some(x) => { s_sum = s_sum + x; } | None => { yield 31; } }
    match stack_pop(st) { | Some(x) => { yield 32; } | None => { s_sum = s_sum + 0; } }
    when s_sum != 42 { yield 33; }

    Queue_i64 q = queue_new(8);
    queue_push(q, 19);
    queue_push(q, 23);
    int64 q_sum = 0;
    match queue_pop(q) { | Some(x) => { q_sum = q_sum + x; } | None => { yield 34; } }
    match queue_pop(q) { | Some(x) => { q_sum = q_sum + x; } | None => { yield 35; } }
    match queue_pop(q) { | Some(x) => { yield 36; } | None => { q_sum = q_sum + 0; } }
    when q_sum != 42 { yield 37; }

    emit "M115_STDLIB_FULL_OK json=OK csv=OK stack_queue_option=OK";
    yield 0;
}
'@
Run-IrTest "M115-D2: JSON, CSV, Stack, Queue & Option Some/None under Unified IR" $stdFullCode

# ==============================================================================
# E. Core Language & Modulo (%) Edge Cases (Pos/Neg/INT64_MIN/Zero-Divisor Trap)
# ==============================================================================
$langEdgeCode = @'
record Pair { a = int64; b = int64; }
variant Res {
    | Ok(v = int64)
    | Err(e = int64)
}

process id_gen<T: numeric>(T x) -> T {
    yield x;
}

process safe_div(int64 x, int64 y) -> Res {
    when y == 0 { yield variant_init Res(Err = 0 - 1); }
    yield variant_init Res(Ok = x / y);
}

process main() -> int64 {
    // 1. Modulo (%) positive, negative, INT64_MIN % -1, INT64_MAX
    when (47 % 5) != 2 || (100 % 10) != 0 { yield 10; }
    int64 neg_a = -47;
    int64 neg_b = -5;
    when (neg_a % 5) != -2 { yield 11; }
    when (47 % neg_b) != 2 { yield 12; }
    when (neg_a % neg_b) != -2 { yield 13; }
    int64 i64_min = -9223372036854775807 - 1;
    int64 neg1 = -1;
    when (i64_min % neg1) != 0 { yield 14; }
    when (i64_min % 2) != 0 { yield 15; }
    when (9223372036854775807 % 1000) != 807 { yield 16; }

    // 2. Generics (int64 + float64)
    when id_gen<int64>(42) != 42 { yield 20; }
    float64 f = id_gen<float64>(3.5);
    when f < 3.49 || f > 3.51 { yield 21; }

    // 3. Variant + Match
    int64 v1 = 0;
    match safe_div(84, 2) { | Ok(val) => { v1 = val; } | Err(e) => { v1 = e; } }
    when v1 != 42 { yield 22; }
    int64 v2 = 0;
    match safe_div(10, 0) { | Ok(val) => { v2 = val; } | Err(e) => { v2 = e; } }
    when v2 != -1 { yield 23; }

    // 4. Array, for-in, continue, record, short-circuit (z != 0 && 10/z avoids div-zero trap 98)
    array<int64> arr = [10, 20, 12];
    int64 sum = 0;
    for x in arr { sum = sum + x; }
    when sum != 42 { yield 24; }
    int64 rsum = 0;
    for i in 1..5 {
        when i == 3 { continue; }
        rsum = rsum + i;
    }
    when rsum != 7 { yield 25; }
    Pair p = record_init Pair { a = 20, b = 22 };
    int64 z = 0;
    when z != 0 && (10 / z) == 1 { yield 26; }
    when z == 0 || (10 / z) == 1 { z = 1; }
    when z != 1 || p.a + p.b != 42 { yield 27; }

    emit "M115_LANG_EDGE_OK mod_neg_min=OK generics=OK match=OK short_circuit=OK";
    yield 0;
}
'@
Run-IrTest "M115-E1: Core Language & % Edge Cases (Pos/Neg/INT64_MIN % -1/Generics/Match/Short-Circuit)" $langEdgeCode

$modZeroCode = @'
process main() -> int64 {
    int64 a = 47;
    int64 z = 0;
    yield a % z;
}
'@
Run-IrTest "M115-E2: Modulo Zero-Divisor Fault Injection (0xC0000094 STATUS_INTEGER_DIVIDE_BY_ZERO)" $modZeroCode $StdlibDir -1073741676

Remove-Item -Recurse -Force $TmpDir -ErrorAction SilentlyContinue
Write-Host "M115 v1.0 Release Audit Summary: passed=$passed failed=$failed"
if ($failed -gt 0) { exit 1 }
exit 0
