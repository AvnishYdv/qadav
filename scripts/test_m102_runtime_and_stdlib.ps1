$ErrorActionPreference = 'Stop'
$Compiler = Join-Path $PSScriptRoot '..\bin\qyn_native.exe'
$StdlibDir = Join-Path $PSScriptRoot '..\stdlib'
$InternalDir = Join-Path $PSScriptRoot '..\internal\qadav_native'
$TmpDir = Join-Path $PSScriptRoot '..\tmp_m102_tests'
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

# TEST 1: Phase A & B - QRegion & SafeBuffer (Allocation, Reset, VirtualFree, UAF, Double-Free, Ownership Transfer, OOB)
Run-Case "M102 TEST 1: QRegion + SafeBuffer UAF/Double-Free/Transfer/OOB/VirtualFree" {
    $src = @"
import memory;
process main() -> int64 {
    QRegion r = region_new(4096);
    when r.is_freed != 0 { yield 1; }
    int64 i = 0;
    cycle i < 100 {
        int64 p = region_alloc(r, 32);
        when p == 0 { yield 2; }
        i = i + 1;
    }
    when region_live_bytes(r) != 3200 { yield 3; }
    when region_reset(r) != 0 { yield 4; }
    when region_live_bytes(r) != 0 { yield 5; }
    when r.peak_used != 3200 { yield 6; }
    int64 p2 = region_alloc(r, 5000);
    when p2 != 0 { yield 7; }
    when region_destroy(r) != 0 { yield 8; }
    // Double-free prevented (-2) and Use-after-free prevented (0)
    when region_destroy(r) != -2 { yield 9; }
    when region_alloc(r, 16) != 0 { yield 10; }

    SafeBuffer b1 = sbuf_new(64);
    when sbuf_set_byte(b1, 10, 77) != 0 { yield 11; }
    when sbuf_set_byte(b1, 99, 1) != -1 { yield 12; }
    SafeBuffer b2 = sbuf_transfer(b1);
    // Moved source cannot be read or freed
    when sbuf_get_byte(b1, 10) != -1 { yield 13; }
    when sbuf_free(b1) != -2 { yield 14; }
    // Destination owns buffer
    when sbuf_get_byte(b2, 10) != 77 { yield 15; }
    when sbuf_free(b2) != 0 { yield 16; }
    when sbuf_free(b2) != -2 { yield 17; }
    yield 42;
}
"@
    $f = Join-Path $TmpDir 't1_mem.ydv'; Set-Content $f $src -Encoding UTF8
    $e = Join-Path $TmpDir 't1_mem.exe'
    & $Compiler $f -I $StdlibDir -o $e | Out-Null; if ($LASTEXITCODE -ne 0) { throw "build rc=$LASTEXITCODE" }
    & $e | Out-Null; if ($LASTEXITCODE -ne 42) { throw "exit=$LASTEXITCODE (expected 42)" }
}

# TEST 2: Phase C - Queue_i64, Stack_i64, StrBuilder (Unified IR)
Run-Case "M102 TEST 2: Native Collections (Queue_i64, Stack_i64, StrBuilder)" {
    $src = @"
import collections_rt;
process main() -> int64 {
    Queue_i64 q = queue_new(8);
    int64 i = 0;
    cycle i < 200 {
        when queue_push(q, i * 3) != 0 { yield 1; }
        i = i + 1;
    }
    when queue_len(q) != 200 { yield 2; }
    int64 ok = 1;
    i = 0;
    cycle i < 200 {
        Option_i64 pv = queue_pop(q);
        match pv {
            | Some(v) => { when v != i * 3 { ok = 0; } }
            | None => { ok = 0; }
        }
        i = i + 1;
    }
    when ok == 0 || queue_len(q) != 0 { yield 3; }
    when queue_free(q) != 0 { yield 4; }

    Stack_i64 st = stack_new(8);
    i = 0;
    cycle i < 100 { stack_push(st, i); i = i + 1; }
    Option_i64 top = stack_pop(st);
    int64 topv = -1;
    match top {
        | Some(v) => { topv = v; }
        | None => { topv = -1; }
    }
    when topv != 99 || stack_len(st) != 99 { yield 5; }
    stack_free(st);

    StrBuilder sb = sb_new(16);
    sb_append_cstr(sb, "Qadav-");
    sb_append_i64(sb, -102);
    when sb_len(sb) != 10 { yield 6; }
    sb_free(sb);
    yield 42;
}
"@
    $f = Join-Path $TmpDir 't2_col.ydv'; Set-Content $f $src -Encoding UTF8
    $e = Join-Path $TmpDir 't2_col.exe'
    & $Compiler $f -I $StdlibDir -o $e | Out-Null; if ($LASTEXITCODE -ne 0) { throw "build rc=$LASTEXITCODE" }
    & $e | Out-Null; if ($LASTEXITCODE -ne 42) { throw "exit=$LASTEXITCODE (expected 42)" }
}

# TEST 2b: Phase C - Map<K,V> & Set<T>
Run-Case "M102 TEST 2b: Generic Map<K,V> & Set<T> collision/rehash/dedup" {
    $src = @"
import map;
import set;
process main() -> int64 {
    Map<int64, int64> mp = map_new<int64, int64>();
    int64 i = 0;
    cycle i < 150 { map_put<int64, int64>(mp, i, i + 1000); i = i + 1; }
    map_put<int64, int64>(mp, 42, 9999);
    when map_len<int64, int64>(mp) != 150 { yield 7; }
    Option<int64> mv = map_get<int64, int64>(mp, 42);
    int64 got42 = 0;
    match mv {
        | Some(v) => { got42 = v; }
        | None => { got42 = 0; }
    }
    when got42 != 9999 { yield 8; }

    Set<int64> s = set_new<int64>();
    set_add<int64>(s, 10); set_add<int64>(s, 10); set_add<int64>(s, 20);
    when set_len<int64>(s) != 2 || set_has<int64>(s, 20) != 1 { yield 9; }
    yield 42;
}
"@
    $f = Join-Path $TmpDir 't2b_map.ydv'; Set-Content $f $src -Encoding UTF8
    $e = Join-Path $TmpDir 't2b_map.exe'
    & $Compiler $f -I $StdlibDir -o $e | Out-Null; if ($LASTEXITCODE -ne 0) { throw "build rc=$LASTEXITCODE" }
    & $e | Out-Null; if ($LASTEXITCODE -ne 42) { throw "exit=$LASTEXITCODE (expected 42)" }
}

# TEST 3: Phase D1 - Filesystem binary write/read/size/error
Run-Case "M102 TEST 3: Filesystem binary I/O, size & missing-file handling" {
    $probe = (Join-Path $TmpDir 'fs_bin.dat').Replace('\', '\\')
    $src = @"
import filesystem;
import memory;
process main() -> int64 {
    when fs_size("nonexistent_m102_file.xyz") != -1 { yield 1; }
    int64 buf = mem_alloc_bytes(64);
    pe_set_byte(buf, 0, 81);
    pe_set_byte(buf, 1, 68);
    pe_set_byte(buf, 2, 86);
    pe_set_byte(buf, 3, 102);
    when fs_write_bytes("$probe", buf, 4) != 4 { yield 2; }
    when fs_size("$probe") != 4 { yield 3; }
    int64 out_len = mem_alloc_bytes(16);
    int64 rbuf = fs_read_bytes("$probe", 1024, out_len);
    when rbuf == 0 { yield 4; }
    when pe_get_byte(rbuf, 0) != 81 || pe_get_byte(rbuf, 3) != 102 { yield 5; }
    mem_free_bytes(buf);
    mem_free_bytes(out_len);
    mem_free_bytes(rbuf);
    fs_delete("$probe");
    when fs_exists("$probe") != 0 { yield 6; }
    yield 42;
}
"@
    $f = Join-Path $TmpDir 't3_fs.ydv'; Set-Content $f $src -Encoding UTF8
    $e = Join-Path $TmpDir 't3_fs.exe'
    & $Compiler $f -I $StdlibDir -o $e | Out-Null; if ($LASTEXITCODE -ne 0) { throw "build rc=$LASTEXITCODE" }
    & $e | Out-Null; if ($LASTEXITCODE -ne 42) { throw "exit=$LASTEXITCODE (expected 42)" }
}

# TEST 4: Phase D2 - JSON parser, serializer & malformed negative cases
Run-Case "M102 TEST 4: stdlib/json.ydv parse, stringify & malformed rejection" {
    $src = @"
import json;
process main() -> int64 {
    text doc = "{\"lang\":\"Qadav\",\"ver\":102,\"ok\":true,\"items\":[1,2,3]}";
    when json_validate(doc) != 1 { yield 1; }
    when json_get_int(doc, "ver", -1) != 102 { yield 2; }
    when json_get_bool(doc, "ok", -1) != 1 { yield 3; }
    text lng = json_get_str(doc, "lang");
    when pe_get_byte(lng, 0) != 81 || pe_get_byte(lng, 4) != 118 { yield 4; }
    when json_arr_len("[10, 20, 30, 40]") != 4 { yield 5; }
    text ser = json_stringify_kv2("name", "aether", "score", 99);
    when json_validate(ser) != 1 { yield 6; }
    when json_get_int(ser, "score", 0) != 99 { yield 7; }
    // Malformed JSON checks
    when json_validate("{\"a\":}") != 0 { yield 8; }
    when json_validate("[1,2,]") != 0 { yield 9; }
    when json_validate("\"unclosed") != 0 { yield 10; }
    yield 42;
}
"@
    $f = Join-Path $TmpDir 't4_json.ydv'; Set-Content $f $src -Encoding UTF8
    $e = Join-Path $TmpDir 't4_json.exe'
    & $Compiler $f -I $StdlibDir -o $e | Out-Null; if ($LASTEXITCODE -ne 0) { throw "build rc=$LASTEXITCODE" }
    & $e | Out-Null; if ($LASTEXITCODE -ne 42) { throw "exit=$LASTEXITCODE (expected 42)" }
}

# TEST 5: Phase D3 - stdlib/http.ydv protocol + real WinSock2 TCP loopback
Run-Case "M102 TEST 5: stdlib/http.ydv protocol + WinSock2 TCP/HTTP loopback" {
    $src = @"
import http;
declare i64 @WSAStartup(i64, i64)
declare i64 @WSACleanup()
declare i64 @socket(i64, i64, i64)
declare i64 @bind(i64, i64, i64)
declare i64 @listen(i64, i64)
declare i64 @accept(i64, i64, i64)
declare i64 @connect(i64, i64, i64)
declare i64 @send(i64, i64, i64, i64)
declare i64 @recv(i64, i64, i64, i64)
declare i64 @closesocket(i64)
declare i64 @VirtualAlloc(i64, i64, i64, i64)

process main() -> int64 {
    text req = http_build_get("127.0.0.1", "/ping");
    text resp = http_build_response(200, "text/plain", "PONG");
    when http_parse_status(resp) != 200 { yield 1; }
    text body = http_parse_body(resp);
    when pe_get_byte(body, 0) != 80 || pe_get_byte(body, 3) != 71 { yield 2; }

    int64 wsa = VirtualAlloc(0, 512, 12288, 4);
    when WSAStartup(514, wsa) != 0 { yield 3; }
    int64 srv = socket(2, 1, 6);
    int64 addr = VirtualAlloc(0, 32, 12288, 4);
    // AF_INET=2, port 18102 (0x46B6 -> htons 0xB646 -> bytes 0x46,0xB6), 127.0.0.1 (0x0100007F)
    pe_set_byte(addr, 0, 2); pe_set_byte(addr, 1, 0);
    pe_set_byte(addr, 2, 70); pe_set_byte(addr, 3, 182);
    pe_set_byte(addr, 4, 127); pe_set_byte(addr, 5, 0); pe_set_byte(addr, 6, 0); pe_set_byte(addr, 7, 1);
    when bind(srv, addr, 16) != 0 { closesocket(srv); WSACleanup(); yield 4; }
    when listen(srv, 2) != 0 { closesocket(srv); WSACleanup(); yield 5; }

    int64 cli = socket(2, 1, 6);
    when connect(cli, addr, 16) != 0 { closesocket(cli); closesocket(srv); WSACleanup(); yield 6; }
    int64 acc = accept(srv, 0, 0);
    when acc < 0 { closesocket(cli); closesocket(srv); WSACleanup(); yield 7; }

    // Send HTTP request cli -> acc, then HTTP response acc -> cli
    int64 rlen = 0; cycle pe_get_byte(req, rlen) != 0 { rlen = rlen + 1; }
    send(cli, req, rlen, 0);
    int64 rbuf = VirtualAlloc(0, 512, 12288, 4);
    int64 n1 = recv(acc, rbuf, 511, 0);
    when n1 <= 0 { closesocket(acc); closesocket(cli); closesocket(srv); WSACleanup(); yield 8; }

    int64 splen = 0; cycle pe_get_byte(resp, splen) != 0 { splen = splen + 1; }
    send(acc, resp, splen, 0);
    int64 cbuf = VirtualAlloc(0, 512, 12288, 4);
    int64 n2 = recv(cli, cbuf, 511, 0);
    pe_set_byte(cbuf, n2, 0);
    int64 st_rc = http_parse_status(cbuf);
    closesocket(acc); closesocket(cli); closesocket(srv); WSACleanup();
    when st_rc != 200 { yield 9; }
    yield 42;
}
"@
    $f = Join-Path $TmpDir 't5_http.ydv'; Set-Content $f $src -Encoding UTF8
    $e = Join-Path $TmpDir 't5_http.exe'
    & $Compiler $f -I $StdlibDir -o $e | Out-Null; if ($LASTEXITCODE -ne 0) { throw "build rc=$LASTEXITCODE" }
    & $e | Out-Null; if ($LASTEXITCODE -ne 42) { throw "exit=$LASTEXITCODE (expected 42)" }
}

# TEST 6: Phase D4 - NIST FIPS-202 SHA3-256 KAT Vectors
Run-Case "M102 TEST 6: FIPS-202 SHA3-256 NIST KAT vectors (empty & 'abc')" {
    $src = @"
import sha3;
process main() -> int64 {
    // NIST FIPS-202 SHA3-256("") = a7ffc6f8bf1ed766 51c14756a061d662 f580ff4de43b49fa 82d80a4b80f8434a
    // Little-endian w0 = 0x66d71ebff8c6ffa7 = 7410426191845654439
    Sha3Digest d0 = sha3_256_bytes("", 0);
    when d0.w0 != 7410425521722818471 { yield 1; }
    // NIST FIPS-202 SHA3-256("abc") = 3a985da74fe225b2 045c172d6bd390bd 855f086e3e9d525b 46bfe24511431532
    // Little-endian w0 = 0xb225e24fa75d983a = -5609830106021357510
    Sha3Digest d1 = sha3_256_bytes("abc", 3);
    when d1.w0 != -5609828929081862086 { yield 2; }
    yield 42;
}
"@
    $f = Join-Path $TmpDir 't6_sha3.ydv'; Set-Content $f $src -Encoding UTF8
    $e = Join-Path $TmpDir 't6_sha3.exe'
    & $Compiler $f -I $InternalDir -o $e | Out-Null; if ($LASTEXITCODE -ne 0) { throw "build rc=$LASTEXITCODE" }
    & $e | Out-Null; if ($LASTEXITCODE -ne 42) { throw "exit=$LASTEXITCODE (expected 42)" }
}

# TEST 7: Phase E - Real Parallel OS Threads (CreateThread + WaitForSingleObject + atomic_add64)
Run-Case "M102 TEST 7: 4-Thread Parallel CreateThread + atomic_add64 (LOCK XADD)" {
    $src = @"
declare i64 @CreateThread(i64, i64, i64, i64, i64, i64)
declare i64 @WaitForSingleObject(i64, i64)
declare i64 @CloseHandle(i64)
declare i64 @atomic_add64(i64, i64)
declare i64 @VirtualAlloc(i64, i64, i64, i64)
declare void @pe_set_u64(i64, i64, i64)

process worker_fn(int64 arg_ptr) -> int64 {
    int64 cnt_ptr = atomic_add64(arg_ptr, 0);
    int64 i = 0;
    cycle i < 50000 {
        atomic_add64(cnt_ptr, 1);
        i = i + 1;
    }
    yield 0;
}

process main() -> int64 {
    int64 shared_cnt = VirtualAlloc(0, 64, 12288, 4);
    int64 arg = VirtualAlloc(0, 64, 12288, 4);
    pe_set_u64(arg, 0, shared_cnt);

    int64 tid = VirtualAlloc(0, 32, 12288, 4);
    int64 h0 = CreateThread(0, 0, fn_addr(worker_fn), arg, 0, tid);
    int64 h1 = CreateThread(0, 0, fn_addr(worker_fn), arg, 0, tid);
    int64 h2 = CreateThread(0, 0, fn_addr(worker_fn), arg, 0, tid);
    int64 h3 = CreateThread(0, 0, fn_addr(worker_fn), arg, 0, tid);
    WaitForSingleObject(h0, -1); CloseHandle(h0);
    WaitForSingleObject(h1, -1); CloseHandle(h1);
    WaitForSingleObject(h2, -1); CloseHandle(h2);
    WaitForSingleObject(h3, -1); CloseHandle(h3);

    int64 total = atomic_add64(shared_cnt, 0);
    when total == 200000 { yield 42; }
    yield 1;
}
"@
    $f = Join-Path $TmpDir 't7_conc.ydv'; Set-Content $f $src -Encoding UTF8
    $e = Join-Path $TmpDir 't7_conc.exe'
    & $Compiler $f -o $e | Out-Null; if ($LASTEXITCODE -ne 0) { throw "build rc=$LASTEXITCODE" }
    & $e | Out-Null; if ($LASTEXITCODE -ne 42) { throw "exit=$LASTEXITCODE (expected 42)" }
}

Remove-Item -Recurse -Force $TmpDir -ErrorAction SilentlyContinue
Write-Host "M102 Runtime & Stdlib Summary: passed=$passed failed=$failed"
if ($failed -gt 0) { exit 1 }
exit 0
