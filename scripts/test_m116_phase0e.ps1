$ErrorActionPreference = "Stop"
$Root = (Get-Item $PSScriptRoot).Parent.FullName
$Compiler = Join-Path $Root "bin\qyn_native.exe"
$StdlibDir = Join-Path $Root "stdlib"
$InternalDir = Join-Path $Root "internal\qadav_native"
$BinDir = Join-Path $Root "bin"
$TmpDir = Join-Path $Root "tmp_m116_phase0e"

if (Test-Path $TmpDir) { Remove-Item $TmpDir -Recurse -Force }
New-Item -ItemType Directory -Force -Path $TmpDir | Out-Null

$passed = 0
$failed = 0

Write-Host "=== M116 Phase 0E End-to-End QA & Integration Suite ==="
Write-Host "Compiler: $Compiler (SHA256=$((Get-FileHash $Compiler -Algorithm SHA256).Hash))"

function Assert-True {
    param([string]$Name, [bool]$Condition, [string]$Detail = "")
    if ($Condition) {
        Write-Host "[PASS] $Name" -ForegroundColor Green
        $script:passed++
    } else {
        Write-Host "[FAIL] $Name $Detail" -ForegroundColor Red
        $script:failed++
    }
}

function Invoke-YdvCase {
    param(
        [string]$Name,
        [string]$Code,
        [string[]]$ExtraArgs = @("--ir-backend"),
        [string[]]$IncludeDirs = @($StdlibDir),
        [int]$ExpectedExit = 0,
        [string]$ExpectedStdoutContains = $null
    )
    $safeName = ($Name -replace '[^a-zA-Z0-9_]', '_')
    $src = Join-Path $TmpDir "$safeName.ydv"
    $exe = Join-Path $TmpDir "$safeName.exe"
    [System.IO.File]::WriteAllText($src, $Code, [System.Text.Encoding]::UTF8)

    $incArgs = @()
    foreach ($d in $IncludeDirs) {
        $incArgs += "-I"
        $incArgs += $d
    }

    $prev = $ErrorActionPreference
    $ErrorActionPreference = "Continue"
    $cOut = (& $Compiler $src @incArgs @ExtraArgs -o $exe 2>&1 | Out-String).Trim()
    $cRc = $LASTEXITCODE
    $ErrorActionPreference = $prev

    if ($cRc -ne 0) {
        Write-Host "[FAIL] $Name : COMPILE rc=$cRc out=$cOut" -ForegroundColor Red
        $script:failed++
        Remove-Item $src, $exe, "$exe.obj" -Force -ErrorAction SilentlyContinue
        return $null
    }

    $psi = [System.Diagnostics.ProcessStartInfo]::new($exe)
    $psi.WorkingDirectory = $TmpDir
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.UseShellExecute = $false
    $p = [System.Diagnostics.Process]::Start($psi)
    $stdout = $p.StandardOutput.ReadToEnd().Trim()
    $stderr = $p.StandardError.ReadToEnd().Trim()
    $exited = $p.WaitForExit(15000)
    if (-not $exited) {
        try { $p.Kill() } catch {}
        Write-Host "[FAIL] $Name : TIMEOUT (>15s)" -ForegroundColor Red
        $script:failed++
        Remove-Item $src, $exe, "$exe.obj" -Force -ErrorAction SilentlyContinue
        return $null
    }
    $rc = $p.ExitCode
    Remove-Item $src, $exe, "$exe.obj" -Force -ErrorAction SilentlyContinue

    if ($rc -ne $ExpectedExit) {
        Write-Host "[FAIL] $Name : RUN rc=$rc (expected $ExpectedExit) stdout='$stdout' stderr='$stderr'" -ForegroundColor Red
        $script:failed++
        return $null
    }
    if (-not [string]::IsNullOrEmpty($ExpectedStdoutContains) -and -not ($stdout.Contains($ExpectedStdoutContains))) {
        Write-Host "[FAIL] $Name : STDOUT '$stdout' missing '$ExpectedStdoutContains'" -ForegroundColor Red
        $script:failed++
        return $null
    }
    Write-Host "[PASS] $Name (rc=$rc) $stdout" -ForegroundColor Green
    $script:passed++
    return $stdout
}

# ============================================================================
# 1. CORE STDLIB (--ir-backend)
# ============================================================================
Write-Host "`n--- [1] Core Stdlib (--ir-backend) ---"

$coreStringCode = @'
import string;
declare i64 @VirtualAlloc(i64, i64, i64, i64)
declare i64 @VirtualFree(i64, i64, i64)
declare void @pe_set_byte(i64, i64, i64)

process main() -> int64 {
    // Null guards
    when utf8_is_valid(0) != 0 { yield 1; }
    when utf8_char_count(0) != 0 { yield 2; }
    when utf8_char_to_byte_offset(0, 0) != (0 - 1) { yield 3; }
    when str_starts_with(0, "a") != 0 { yield 4; }
    when str_starts_with("abc", 0) != 0 { yield 5; }
    when is_empty_text(0) != affirm { yield 6; }
    when is_not_empty_text(0) != deny { yield 7; }
    when text_equals(0, "a") != deny { yield 8; }
    when text_equals(0, 0) != affirm { yield 9; }

    // Valid UTF-8 (ASCII + 2-byte + 3-byte + 4-byte)
    when utf8_is_valid("hello") != 1 { yield 10; }
    int64 buf = VirtualAlloc(0, 32, 12288, 4);
    // "A" + U+00E9 (C3 A9) + U+20AC (E2 82 AC) + U+1F600 (F0 9F 98 80) + NUL
    pe_set_byte(buf, 0, 65);
    pe_set_byte(buf, 1, 195); pe_set_byte(buf, 2, 169);
    pe_set_byte(buf, 3, 226); pe_set_byte(buf, 4, 130); pe_set_byte(buf, 5, 172);
    pe_set_byte(buf, 6, 240); pe_set_byte(buf, 7, 159); pe_set_byte(buf, 8, 152); pe_set_byte(buf, 9, 128);
    pe_set_byte(buf, 10, 0);
    when utf8_is_valid(buf) != 1 { yield 11; }
    when utf8_char_count(buf) != 4 { yield 12; }
    when utf8_char_to_byte_offset(buf, 2) != 3 { yield 13; }
    when utf8_char_to_byte_offset(buf, 3) != 6 { yield 14; }

    // Truncated UTF-8 sequences (OOB fix verification: NUL inside multi-byte sequence)
    pe_set_byte(buf, 0, 194); pe_set_byte(buf, 1, 0); // 2-byte truncated
    when utf8_is_valid(buf) != 0 { yield 15; }
    pe_set_byte(buf, 0, 226); pe_set_byte(buf, 1, 130); pe_set_byte(buf, 2, 0); // 3-byte truncated
    when utf8_is_valid(buf) != 0 { yield 16; }
    pe_set_byte(buf, 0, 240); pe_set_byte(buf, 1, 159); pe_set_byte(buf, 2, 152); pe_set_byte(buf, 3, 0); // 4-byte truncated
    when utf8_is_valid(buf) != 0 { yield 17; }
    // Overlong 2-byte (C0 80) & surrogate (ED A0 80)
    pe_set_byte(buf, 0, 192); pe_set_byte(buf, 1, 128); pe_set_byte(buf, 2, 0);
    when utf8_is_valid(buf) != 0 { yield 18; }
    pe_set_byte(buf, 0, 237); pe_set_byte(buf, 1, 160); pe_set_byte(buf, 2, 128); pe_set_byte(buf, 3, 0);
    when utf8_is_valid(buf) != 0 { yield 19; }
    VirtualFree(buf, 0, 32768);

    // text_concat, text_equals, is_empty_text
    text joined = text_concat("qa", "dav");
    when text_equals(joined, "qadav") != affirm { yield 20; }
    when text_not_equals(joined, "other") != affirm { yield 21; }
    when is_empty_text("") != affirm { yield 22; }
    when is_not_empty_text("") != deny { yield 23; }
    when is_not_empty_text(joined) != affirm { yield 24; }
    when str_starts_with(joined, "qa") != 1 { yield 25; }

    emit "CORE_STRING_OK";
    yield 0;
}
'@
Invoke-YdvCase -Name "0E_Core_String" -Code $coreStringCode -ExpectedStdoutContains "CORE_STRING_OK" | Out-Null

$coreMathCode = @'
import math;

process main() -> int64 {
    int64 imax = 9223372036854775807;
    int64 imin = (0 - imax) - 1;

    // pow_i64 including negative exp
    when pow_i64(2, 10) != 1024 { yield 1; }
    when pow_i64(5, 0) != 1 { yield 2; }
    when pow_i64(2, 0 - 3) != 0 { yield 3; }
    when pow_i64(1, 0 - 5) != 1 { yield 4; }
    when pow_i64(0 - 1, 0 - 2) != 1 { yield 5; }
    when pow_i64(0 - 1, 0 - 3) != (0 - 1) { yield 6; }

    // is_prime_i64 including large prime
    when is_prime_i64(0) != 0 { yield 7; }
    when is_prime_i64(1) != 0 { yield 8; }
    when is_prime_i64(2) != 1 { yield 9; }
    when is_prime_i64(4) != 0 { yield 10; }
    when is_prime_i64(97) != 1 { yield 11; }
    when is_prime_i64(2147483647) != 1 { yield 12; }

    // abs_i64 & gcd_i64 with INT64_MIN
    when abs_i64(0 - 42) != 42 { yield 13; }
    when abs_i64(imin) != imax { yield 14; }
    when gcd_i64(48, 18) != 6 { yield 15; }
    when gcd_i64(imin, 0) != imax { yield 16; }
    when gcd_i64(imin, 16) != 16 { yield 17; }
    when gcd_i64(24, imin) != 8 { yield 18; }

    // abs_f64(-0.0) and lerp_f64
    float64 neg_zero = 0.0 - 0.0;
    float64 az = abs_f64(neg_zero);
    when az != 0.0 { yield 19; }
    when abs_f64(0.0 - 3.5) != 3.5 { yield 20; }
    when lerp_f64(10.0, 20.0, 0.0) != 10.0 { yield 21; }
    when lerp_f64(10.0, 20.0, 1.0) != 20.0 { yield 22; }
    when lerp_f64(10.0, 20.0, 0.5) != 15.0 { yield 23; }

    emit "CORE_MATH_OK";
    yield 0;
}
'@
Invoke-YdvCase -Name "0E_Core_Math" -Code $coreMathCode -ExpectedStdoutContains "CORE_MATH_OK" | Out-Null

$coreRtCode = @'
import collections_rt;
import string;

process main() -> int64 {
    int64 imax = 9223372036854775807;
    int64 imin = (0 - imax) - 1;

    // StrBuilder + null guard + INT64_MIN
    StrBuilder sb = sb_new(4);
    when sb_append_cstr(sb, 0) != (0 - 1) { yield 1; }
    when sb_append_cstr(sb, "val=") != 0 { yield 2; }
    when sb_append_i64(sb, imin) != 0 { yield 3; }
    text s = sb_to_cstr(sb);
    when text_equals(s, "val=-9223372036854775808") != affirm { yield 4; }
    sb_free(sb);

    // Queue_i64 push/pop + growth + freed guard
    Queue_i64 q = queue_new(2);
    when queue_push(q, 10) != 0 { yield 5; }
    when queue_push(q, 20) != 0 { yield 6; }
    when queue_push(q, 30) != 0 { yield 7; }
    when queue_len(q) != 3 { yield 8; }
    when queue_pop_or(q, 0 - 1) != 10 { yield 9; }
    when queue_pop_or(q, 0 - 1) != 20 { yield 10; }
    when queue_pop_or(q, 0 - 1) != 30 { yield 11; }
    queue_free(q);
    when queue_push(q, 99) != (0 - 1) { yield 12; }

    // Stack_i64 push/pop + growth + freed guard
    Stack_i64 st = stack_new(2);
    when stack_push(st, 100) != 0 { yield 13; }
    when stack_push(st, 200) != 0 { yield 14; }
    when stack_push(st, 300) != 0 { yield 15; }
    when stack_len(st) != 3 { yield 16; }
    when stack_pop_or(st, 0 - 1) != 300 { yield 17; }
    when stack_pop_or(st, 0 - 1) != 200 { yield 18; }
    when stack_pop_or(st, 0 - 1) != 100 { yield 19; }
    stack_free(st);
    when stack_push(st, 42) != (0 - 1) { yield 20; }

    emit "CORE_RT_OK";
    yield 0;
}
'@
Invoke-YdvCase -Name "0E_Core_CollectionsRT" -Code $coreRtCode -ExpectedStdoutContains "CORE_RT_OK" | Out-Null

$coreIterCode = @'
import iterator;

process main() -> int64 {
    array<int64> arr = [5, 2, 5, 9, 1];
    when iter_contains<int64>(arr, 9) != 1 { yield 1; }
    when iter_contains<int64>(arr, 7) != 0 { yield 2; }
    when iter_count_eq<int64>(arr, 5) != 2 { yield 3; }
    when iter_sum_i64(arr) != 22 { yield 4; }
    when iter_min_i64(arr) != 1 { yield 5; }
    when iter_max_i64(arr) != 9 { yield 6; }

    emit "CORE_ITER_OK";
    yield 0;
}
'@
Invoke-YdvCase -Name "0E_Core_Iterator" -Code $coreIterCode -ExtraArgs @("--legacy-emitter") -ExpectedStdoutContains "CORE_ITER_OK" | Out-Null

# stdlib/collections.ydv standalone rc=1
$colSrc = Join-Path $StdlibDir "collections.ydv"
$colExe = Join-Path $TmpDir "collections_standalone.exe"
$prev = $ErrorActionPreference; $ErrorActionPreference = "Continue"
$cOutCol = (& $Compiler $colSrc -I $StdlibDir --ir-backend -o $colExe 2>&1 | Out-String).Trim()
$cRcCol = $LASTEXITCODE
$ErrorActionPreference = $prev
if ($cRcCol -ne 0) {
    Assert-True "0E_Collections_Standalone" $false "COMPILE rc=$cRcCol out=$cOutCol"
} else {
    $null = & $colExe
    $rRcCol = $LASTEXITCODE
    Remove-Item $colExe, "$colExe.obj" -Force -ErrorAction SilentlyContinue
    Assert-True "0E_Collections_Standalone (rc=1)" ($rRcCol -eq 1) "got rc=$rRcCol"
}

# ============================================================================
# 2. GENERIC COLLECTIONS (--legacy-emitter)
# ============================================================================
Write-Host "`n--- [2] Generic Collections (--legacy-emitter) ---"

$genCollectionsCode = @'
import option;
import result;
import vec;
import map;
import set;

process main() -> int64 {
    // Option<T>
    Option<int64> o1 = variant_init Option<int64> ( Some = 42 );
    Option<int64> o2 = variant_init Option<int64> ( None );
    when opt_is_some<int64>(o1) != 1 { yield 1; }
    when opt_is_none<int64>(o2) != 1 { yield 2; }
    when opt_unwrap_or<int64>(o1, 0) != 42 { yield 3; }
    when opt_unwrap_or<int64>(o2, 99) != 99 { yield 4; }

    // Result<T, E>
    Result<int64, int64> r1 = variant_init Result<int64, int64> ( Ok = 77 );
    Result<int64, int64> r2 = variant_init Result<int64, int64> ( Err = 5 );
    when res_is_ok<int64, int64>(r1) != 1 { yield 5; }
    when res_is_err<int64, int64>(r2) != 1 { yield 6; }
    when res_unwrap_or<int64, int64>(r1, 0) != 77 { yield 7; }
    when res_unwrap_or<int64, int64>(r2, 123) != 123 { yield 8; }

    // Vec<T>
    Vec<int64> v = vec_new<int64>();
    vec_push<int64>(v, 10);
    vec_push<int64>(v, 20);
    vec_push<int64>(v, 30);
    when vec_len<int64>(v) != 3 { yield 9; }
    when vec_get<int64>(v, 1) != 20 { yield 10; }
    Option<int64> vp = vec_pop<int64>(v);
    when opt_unwrap_or<int64>(vp, 0) != 30 { yield 11; }
    when vec_len<int64>(v) != 2 { yield 12; }

    // Map<int64, int64> (with rehash)
    Map<int64, int64> m = map_new<int64, int64>();
    int64 i = 0;
    cycle i < 20 {
        map_put<int64, int64>(m, i * 3, i * 100);
        i = i + 1;
    }
    when map_has<int64, int64>(m, 15) != 1 { yield 13; }
    when opt_unwrap_or<int64>(map_get<int64, int64>(m, 15), 0 - 1) != 500 { yield 14; }
    when map_remove<int64, int64>(m, 15) != 1 { yield 15; }
    when map_has<int64, int64>(m, 15) != 0 { yield 16; }

    // TextMap<int64> (17+ keys triggering rehash + update + missing key + null guard)
    TextMap<int64> tm = tmap_new<int64>();
    tmap_put<int64>(tm, "k01", 1);  tmap_put<int64>(tm, "k02", 2);  tmap_put<int64>(tm, "k03", 3);
    tmap_put<int64>(tm, "k04", 4);  tmap_put<int64>(tm, "k05", 5);  tmap_put<int64>(tm, "k06", 6);
    tmap_put<int64>(tm, "k07", 7);  tmap_put<int64>(tm, "k08", 8);  tmap_put<int64>(tm, "k09", 9);
    tmap_put<int64>(tm, "k10", 10); tmap_put<int64>(tm, "k11", 11); tmap_put<int64>(tm, "k12", 12);
    tmap_put<int64>(tm, "k13", 13); tmap_put<int64>(tm, "k14", 14); tmap_put<int64>(tm, "k15", 15);
    tmap_put<int64>(tm, "k16", 16); tmap_put<int64>(tm, "k17", 17); tmap_put<int64>(tm, "k18", 18);
    when opt_unwrap_or<int64>(tmap_get<int64>(tm, "k01"), 0) != 1 { yield 17; }
    when opt_unwrap_or<int64>(tmap_get<int64>(tm, "k18"), 0) != 18 { yield 18; }
    tmap_put<int64>(tm, "k10", 1010);
    when opt_unwrap_or<int64>(tmap_get<int64>(tm, "k10"), 0) != 1010 { yield 19; }
    when opt_is_none<int64>(tmap_get<int64>(tm, "missing_key")) != 1 { yield 20; }

    // Set<T>
    Set<int64> s = set_new<int64>();
    set_add<int64>(s, 100);
    set_add<int64>(s, 200);
    set_add<int64>(s, 100);
    when set_len<int64>(s) != 2 { yield 22; }
    when set_has<int64>(s, 200) != 1 { yield 23; }
    when set_remove<int64>(s, 200) != 1 { yield 24; }
    when set_has<int64>(s, 200) != 0 { yield 25; }

    emit "GENERIC_COLLECTIONS_OK";
    yield 0;
}
'@
Invoke-YdvCase -Name "0E_Generic_Collections" -Code $genCollectionsCode -ExtraArgs @("--legacy-emitter") -ExpectedStdoutContains "GENERIC_COLLECTIONS_OK" | Out-Null

# ============================================================================
# 3. I/O & DATA FORMATS (--ir-backend)
# ============================================================================
Write-Host "`n--- [3] I/O & Data Formats (--ir-backend) ---"

$jsonCode = @'
import json;
import string;

process main() -> int64 {
    // Escaping + round-trip
    text raw = "a\"b\\c\nd\te\rf";
    text serialized = json_stringify_kv_str("msg", raw, "ok", "yes");
    when json_validate(serialized) != 1 { yield 1; }
    text parsed_msg = json_get_str(serialized, "msg");
    when text_equals(parsed_msg, raw) != affirm { yield 2; }
    when text_equals(json_get_str(serialized, "ok"), "yes") != affirm { yield 3; }

    // Nested objects/arrays + Unicode
    text nested = "{\"meta\":{\"tag\":\"αβγ\",\"count\":3},\"items\":[10,{\"k\":\"v\"},\"hi\"]}";
    when json_validate(nested) != 1 { yield 4; }
    text items = json_get_val(nested, "items");
    when json_arr_len(items) != 3 { yield 5; }
    when json_arr_get_int(items, 0, 0 - 1) != 10 { yield 6; }
    when text_equals(json_arr_get_str(items, 2), "hi") != affirm { yield 7; }
    text meta = json_get_val(nested, "meta");
    when json_get_int(meta, "count", 0) != 3 { yield 8; }

    // Malformed rejection
    when json_validate("") != 0 { yield 9; }
    when json_validate("{bad}") != 0 { yield 10; }
    when json_validate("[1,2,]") != 0 { yield 11; }
    when json_validate("{\"a\":1") != 0 { yield 12; }
    when json_validate("\"unterminated") != 0 { yield 13; }
    when json_validate(0) != 0 { yield 14; }

    emit "JSON_OK";
    yield 0;
}
'@
Invoke-YdvCase -Name "0E_IO_JSON" -Code $jsonCode -ExpectedStdoutContains "JSON_OK" | Out-Null

$csvCode = @'
import csv;
import string;
declare i64 @VirtualAlloc(i64, i64, i64, i64)
declare i64 @VirtualFree(i64, i64, i64)
declare i64 @pe_get_byte(i64, i64)

process main() -> int64 {
    // Quoting, delimiters, escaped quotes "", empty fields, \n & \r\n
    text doc = "id,\"a,b\",\"say \"\"hi\"\"\",\r\n10,,\"ok\"\n";
    when csv_next_row(doc, 0) <= 0 { yield 1; }
    int64 r2 = csv_next_row(doc, 0);
    when csv_count_fields(doc) != 4 { yield 2; }
    when csv_parse_int_field(doc, 0) != 0 { yield 3; }

    int64 fbuf = VirtualAlloc(0, 256, 12288, 4);
    int64 l1 = csv_parse_str_field(doc, 1, fbuf, 256);
    when l1 != 3 || text_equals(fbuf, "a,b") != affirm { yield 4; }
    int64 l2 = csv_parse_str_field(doc, 2, fbuf, 256);
    when text_equals(fbuf, "say \"hi\"") != affirm { yield 5; }
    int64 l3 = csv_parse_str_field(doc, 3, fbuf, 256);
    when l3 != 0 { yield 6; }

    // Semicolon delimiter
    when csv_count_fields_delim("x;y;z", 59) != 3 { yield 7; }

    // Writer round-trip
    int64 wbuf = VirtualAlloc(0, 512, 12288, 4);
    int64 pos = 0;
    pos = csv_write_field(wbuf, pos, 512, "hello,world", 44);
    pos = csv_write_delim(wbuf, pos, 512, 44);
    pos = csv_write_field(wbuf, pos, 512, "q\"uote", 44);
    pos = csv_write_newline(wbuf, pos, 512, 0);
    when pos <= 0 { yield 8; }
    when csv_count_fields(wbuf) != 2 { yield 9; }
    csv_parse_str_field(wbuf, 0, fbuf, 256);
    when text_equals(fbuf, "hello,world") != affirm { yield 10; }
    csv_parse_str_field(wbuf, 1, fbuf, 256);
    when text_equals(fbuf, "q\"uote") != affirm { yield 11; }

    VirtualFree(fbuf, 0, 32768);
    VirtualFree(wbuf, 0, 32768);
    emit "CSV_OK";
    yield 0;
}
'@
Invoke-YdvCase -Name "0E_IO_CSV" -Code $csvCode -ExpectedStdoutContains "CSV_OK" | Out-Null

$fsIoCode = @'
import filesystem;
import io;
import string;

process main() -> int64 {
    text p = "fs_test_0e.txt";
    fs_delete(p);
    when fs_exists(p) != 0 { yield 1; }

    int64 wr = fs_write_text(p, "Qadav-FS-Test");
    when wr != 13 { yield 2; }
    when fs_exists(p) != 1 { yield 3; }
    when fs_size(p) != 13 { yield 4; }

    text rd = fs_read_text(p);
    when text_equals(rd, "Qadav-FS-Test") != affirm { yield 5; }
    when emit_text_val(rd) != 0 { yield 6; }
    when emit_text_val(0) != (0 - 1) { yield 7; }

    when fs_delete(p) == 0 { yield 8; }
    when fs_exists(p) != 0 { yield 9; }

    // Missing / unwritable error handling
    when fs_size("nonexistent_0e_xyz.txt") != (0 - 1) { yield 10; }
    when text_equals(fs_read_text("nonexistent_0e_xyz.txt"), "") != affirm { yield 11; }
    when fs_write_text("", "x") != (0 - 1) { yield 12; }
    when fs_write_text("nonexistent_dir_0e/file.txt", "x") != (0 - 1) { yield 13; }

    emit "FS_IO_OK";
    yield 0;
}
'@
Invoke-YdvCase -Name "0E_IO_Filesystem" -Code $fsIoCode -ExpectedStdoutContains "FS_IO_OK" | Out-Null

# ============================================================================
# 4. CRYPTO & CHECKPOINTS (--ir-backend)
# ============================================================================
Write-Host "`n--- [4] Crypto (SHA3) & Checkpoints (nn_native) ---"

$sha3Code = @'
import sha3;
declare i64 @VirtualAlloc(i64, i64, i64, i64)
declare i64 @VirtualFree(i64, i64, i64)
declare void @pe_set_byte(i64, i64, i64)

process check_w0_bytes(int64 w0, int64 b0, int64 b1, int64 b2, int64 b3) -> int64 {
    when (w0 & 255) != b0 { yield 0; }
    when ((w0 >> 8) & 255) != b1 { yield 0; }
    when ((w0 >> 16) & 255) != b2 { yield 0; }
    when ((w0 >> 24) & 255) != b3 { yield 0; }
    yield 1;
}

process main() -> int64 {
    // 1. Empty "" -> SHA3-256: a7ffc6f8..., SHA3-512: a69f73cc...
    int64 empty_buf = VirtualAlloc(0, 16, 12288, 4);
    Sha3Digest d256_0 = sha3_256_bytes(empty_buf, 0);
    when check_w0_bytes(d256_0.w0, 167, 255, 198, 248) != 1 { yield 2; }
    Sha3_512Digest d512_0 = sha3_512_bytes(empty_buf, 0);
    when check_w0_bytes(d512_0.w0, 166, 159, 115, 204) != 1 { yield 4; }
    VirtualFree(empty_buf, 0, 32768);

    // 2. "abc" -> SHA3-256: 3a985da7..., SHA3-512: b751850b...
    Sha3Digest d256_abc = sha3_256_bytes("abc", 3);
    when check_w0_bytes(d256_abc.w0, 58, 152, 93, 167) != 1 { yield 6; }
    Sha3_512Digest d512_abc = sha3_512_bytes("abc", 3);
    when check_w0_bytes(d512_abc.w0, 183, 81, 133, 11) != 1 { yield 8; }

    // 3. >136 bytes (200 bytes of 0x61 'a') multi-block sponge absorb
    int64 big_buf = VirtualAlloc(0, 256, 12288, 4);
    int64 i = 0;
    cycle i < 200 { pe_set_byte(big_buf, i, 97); i = i + 1; }
    Sha3Digest d256_200 = sha3_256_bytes(big_buf, 200);
    Sha3Digest d256_200_b = sha3_256_bytes(big_buf, 200);
    Sha3_512Digest d512_200 = sha3_512_bytes(big_buf, 200);
    Sha3_512Digest d512_200_b = sha3_512_bytes(big_buf, 200);
    when d256_200.w0 == 0 && d256_200.w1 == 0 { yield 9; }
    when sha3_ct_compare(d256_200, d256_200_b) != 0 { yield 10; }
    when sha3_ct_compare(d256_200, d256_abc) != 1 { yield 11; }
    when sha3_512_ct_compare(d512_200, d512_200_b) != 0 { yield 12; }
    VirtualFree(big_buf, 0, 32768);

    // 4. Null / negative length guards -> zero digest
    Sha3Digest d_null = sha3_256_bytes(0, 3);
    when d_null.w0 != 0 || d_null.w1 != 0 || d_null.w2 != 0 || d_null.w3 != 0 { yield 13; }
    Sha3Digest d_neg = sha3_256_bytes("abc", 0 - 1);
    when d_neg.w0 != 0 || d_neg.w1 != 0 || d_neg.w2 != 0 || d_neg.w3 != 0 { yield 14; }
    Sha3_512Digest d512_null = sha3_512_bytes(0, 1);
    when d512_null.w0 != 0 || d512_null.w1 != 0 || d512_null.w7 != 0 { yield 15; }
    Sha3_512Digest d512_neg = sha3_512_bytes("abc", 0 - 5);
    when d512_neg.w0 != 0 || d512_neg.w1 != 0 || d512_neg.w7 != 0 { yield 16; }

    emit "SHA3_OK";
    yield 0;
}
'@
Invoke-YdvCase -Name "0E_Crypto_SHA3" -Code $sha3Code -IncludeDirs @($StdlibDir, $InternalDir) -ExpectedStdoutContains "SHA3_OK" | Out-Null

$ckptCode = @'
import nn_native;
import filesystem;
declare i64 @CreateFileA(i64, i64, i64, i64, i64, i64, i64)
declare i64 @ReadFile(i64, i64, i64, i64, i64)
declare i64 @WriteFile(i64, i64, i64, i64, i64)
declare i64 @CloseHandle(i64)
declare i64 @GetFileSize(i64, i64)
declare i64 @VirtualAlloc(i64, i64, i64, i64)
declare i64 @VirtualFree(i64, i64, i64)
declare void @pe_set_byte(i64, i64, i64)
declare i64 @pe_get_byte(i64, i64)

process flip_byte_in_file(text src, text dst, int64 offset) -> int64 {
    int64 gen_rd = 0 - 2147483648;
    int64 hr = CreateFileA(src, gen_rd, 1, 0, 3, 128, 0);
    when hr == (0 - 1) { yield 0 - 1; }
    int64 sz = GetFileSize(hr, 0);
    int64 buf = VirtualAlloc(0, sz + 16, 12288, 4);
    int64 nr = VirtualAlloc(0, 16, 12288, 4);
    ReadFile(hr, buf, sz, nr, 0);
    CloseHandle(hr);
    int64 cur = pe_get_byte(buf, offset);
    when (cur & 1) == 0 { pe_set_byte(buf, offset, cur + 1); } otherwise { pe_set_byte(buf, offset, cur - 1); }
    int64 hw = CreateFileA(dst, 1073741824, 0, 0, 2, 128, 0);
    WriteFile(hw, buf, sz, nr, 0);
    CloseHandle(hw);
    VirtualFree(buf, 0, 32768);
    VirtualFree(nr, 0, 32768);
    yield 0;
}

process main() -> int64 {
    NativeMLP m1 = mlp_new(2, 3, 1, 1337);
    array<float64> x = [1.0, 0.5];
    array<float64> tgt = [0.75];
    mlp_train_step(m1, x, tgt, 0.1);
    mlp_forward(m1, x);
    float64 expected_out = m1.y_pred[0];

    text ckpt = "test_0e.ckpt";
    when mlp_save_checkpoint(m1, ckpt) != 0 { yield 1; }
    when fs_exists("test_0e.ckpt.tmp") != 0 { yield 2; }

    NativeMLP m2 = mlp_new(2, 3, 1, 99);
    when mlp_load_checkpoint(m2, ckpt) != 0 { yield 3; }
    mlp_forward(m2, x);
    float64 diff = m2.y_pred[0] - expected_out;
    when diff < (0.0 - 0.000001) || diff > 0.000001 { yield 4; }

    // Missing file -> -1
    when mlp_load_checkpoint(m2, "missing_0e.ckpt") != (0 - 1) { yield 5; }

    // Bad magic -> -2 (offset 0)
    flip_byte_in_file(ckpt, "bad_magic.ckpt", 0);
    when mlp_load_checkpoint(m2, "bad_magic.ckpt") != (0 - 2) { yield 6; }

    // Bit-flip corruption in payload -> -3 (offset 40)
    flip_byte_in_file(ckpt, "corrupt.ckpt", 40);
    when mlp_load_checkpoint(m2, "corrupt.ckpt") != (0 - 3) { yield 7; }

    // Truncated -> -4
    fs_write_text("trunc.ckpt", "QMLP1234");
    when mlp_load_checkpoint(m2, "trunc.ckpt") != (0 - 4) { yield 8; }

    // Bad version -> -5 (offset 4)
    flip_byte_in_file(ckpt, "bad_ver.ckpt", 4);
    when mlp_load_checkpoint(m2, "bad_ver.ckpt") != (0 - 5) { yield 9; }

    // Dim mismatch -> -6 (same param count 13: 1*4 + 4 + 4*1 + 1 = 13, different dims)
    NativeMLP m_wrong = mlp_new(1, 4, 1, 99);
    when mlp_load_checkpoint(m_wrong, ckpt) != (0 - 6) { yield 10; }

    fs_delete(ckpt);
    fs_delete("bad_magic.ckpt");
    fs_delete("corrupt.ckpt");
    fs_delete("trunc.ckpt");
    fs_delete("bad_ver.ckpt");

    emit "CKPT_OK";
    yield 0;
}
'@
Invoke-YdvCase -Name "0E_NN_Checkpoints" -Code $ckptCode -ExpectedStdoutContains "CKPT_OK" | Out-Null

# ============================================================================
# 5. DEVELOPER TOOLS (bin\*.exe)
# ============================================================================
Write-Host "`n--- [5] Developer Tools ---"

$prev = $ErrorActionPreference; $ErrorActionPreference = "Continue"

# 5a. qyn_cli.exe
$QynCli = Join-Path $BinDir "qyn_cli.exe"
$cliValid = Join-Path $TmpDir "cli_valid.ydv"
$cliInvalid = Join-Path $TmpDir "cli_invalid.ydv"
[System.IO.File]::WriteAllText($cliValid, "process main() -> int64 { emit `"CLI_RUN_OK`"; yield 0; }", [System.Text.Encoding]::UTF8)
[System.IO.File]::WriteAllText($cliInvalid, "process main( -> int64 { yield 0; }", [System.Text.Encoding]::UTF8)

$docOut = (& $QynCli doctor 2>&1 | Out-String)
Assert-True "qyn_cli doctor" ($LASTEXITCODE -eq 0 -and $docOut -match "Qadav Toolchain Doctor") "rc=$LASTEXITCODE"

$chkOk = (& $QynCli check $cliValid 2>&1 | Out-String)
Assert-True "qyn_cli check valid" ($LASTEXITCODE -eq 0) "rc=$LASTEXITCODE out=$chkOk"

$chkBad = (& $QynCli check $cliInvalid 2>&1 | Out-String)
Assert-True "qyn_cli check invalid" ($LASTEXITCODE -ne 0) "rc=$LASTEXITCODE"

$chkMiss = (& $QynCli check (Join-Path $TmpDir "no_such_file.ydv") 2>&1 | Out-String)
Assert-True "qyn_cli check missing" ($LASTEXITCODE -ne 0) "rc=$LASTEXITCODE"

Push-Location $TmpDir
$bldOut = (& $QynCli build $cliValid 2>&1 | Out-String)
Assert-True "qyn_cli build" ($LASTEXITCODE -eq 0 -and (Test-Path (Join-Path $TmpDir "qyn_out.exe"))) "rc=$LASTEXITCODE out=$bldOut"

$runOut = (& $QynCli run $cliValid 2>&1 | Out-String)
Assert-True "qyn_cli run" ($LASTEXITCODE -eq 0 -and $runOut -match "CLI_RUN_OK") "rc=$LASTEXITCODE out=$runOut"
Pop-Location

$badArgsOut = (& $QynCli bogus 2>&1 | Out-String)
Assert-True "qyn_cli invalid args (rc=1)" ($LASTEXITCODE -eq 1) "rc=$LASTEXITCODE"

# 5b. qadav_lsp.exe (Content-Length framed JSON-RPC)
$QadavLsp = Join-Path $BinDir "qadav_lsp.exe"
function Format-LspMsg([string]$json) {
    $bytes = [System.Text.Encoding]::UTF8.GetByteCount($json)
    return "Content-Length: $bytes`r`n`r`n$json"
}
$lspInput = (Format-LspMsg '{"jsonrpc":"2.0","id":1,"method":"initialize","params":{}}') +
            (Format-LspMsg '{"jsonrpc":"2.0","method":"initialized","params":{}}') +
            (Format-LspMsg '{"jsonrpc":"2.0","method":"textDocument/didOpen","params":{"textDocument":{"uri":"file:///test.ydv","languageId":"qadav","version":1,"text":"process hello() -> int64 { yield 0; }"}}}') +
            (Format-LspMsg '{"jsonrpc":"2.0","method":"textDocument/didChange","params":{"textDocument":{"uri":"file:///test.ydv","version":2},"contentChanges":[{"text":"process bad( -> int64 { yield 0; }"}]}}') +
            (Format-LspMsg '{"jsonrpc":"2.0","id":2,"method":"textDocument/completion","params":{"textDocument":{"uri":"file:///test.ydv"},"position":{"line":0,"character":0}}}') +
            (Format-LspMsg '{"jsonrpc":"2.0","id":3,"method":"shutdown"}') +
            (Format-LspMsg '{"jsonrpc":"2.0","method":"exit"}')

$psiLsp = [System.Diagnostics.ProcessStartInfo]::new($QadavLsp)
$psiLsp.WorkingDirectory = $Root
$psiLsp.RedirectStandardInput = $true
$psiLsp.RedirectStandardOutput = $true
$psiLsp.RedirectStandardError = $true
$psiLsp.UseShellExecute = $false
$pLsp = [System.Diagnostics.Process]::Start($psiLsp)
$pLsp.StandardInput.Write($lspInput)
$pLsp.StandardInput.Close()
$lspOut = $pLsp.StandardOutput.ReadToEnd()
$pLsp.WaitForExit(15000) | Out-Null
Assert-True "qadav_lsp JSON-RPC lifecycle + publishDiagnostics + completion" (
    $pLsp.ExitCode -eq 0 -and
    $lspOut -match '"id":1' -and
    $lspOut -match 'publishDiagnostics' -and
    $lspOut -match '"severity":1' -and
    $lspOut -match '"id":2' -and
    $lspOut -match '"id":3'
) "rc=$($pLsp.ExitCode) outLen=$($lspOut.Length)"

# 5c. qadav_dbg.exe
$QadavDbg = Join-Path $BinDir "qadav_dbg.exe"
$dbgOkSrc = Join-Path $TmpDir "dbg_ok.ydv"
$dbgOkExe = Join-Path $TmpDir "dbg_ok.exe"
[System.IO.File]::WriteAllText($dbgOkSrc, "process helper⦅⦆ → int64 ⟦ yield 7 · ⟧`nprocess main⦅⦆ → int64 ⟦ yield 0 · ⟧", [System.Text.Encoding]::UTF8)
$null = & $Compiler $dbgOkSrc --ir-backend -o $dbgOkExe 2>&1
$dbgOkOut = (& $QadavDbg $dbgOkSrc $dbgOkExe 2>&1 | Out-String)
Assert-True "qadav_dbg normal exit + Unicode process helper" ($LASTEXITCODE -eq 0 -and $dbgOkOut -match "symbols=2" -and $dbgOkOut -match "exit_code=0" -and $dbgOkOut -match "status=OK") "rc=$LASTEXITCODE out=$dbgOkOut"

$dbgTrapSrc = Join-Path $TmpDir "dbg_trap.ydv"
$dbgTrapExe = Join-Path $TmpDir "dbg_trap.exe"
[System.IO.File]::WriteAllText($dbgTrapSrc, "process main() -> int64 { array<int64> a = [1, 2]; yield a[10]; }", [System.Text.Encoding]::UTF8)
$null = & $Compiler $dbgTrapSrc --ir-backend -o $dbgTrapExe 2>&1
$dbgTrapOut = (& $QadavDbg $dbgTrapSrc $dbgTrapExe 2>&1 | Out-String)
Assert-True "qadav_dbg runtime trap exit_code=99 ARRAY_BOUNDS_OOB" ($LASTEXITCODE -eq 0 -and $dbgTrapOut -match "exit_code=99" -and $dbgTrapOut -match "ARRAY_BOUNDS_OOB") "rc=$LASTEXITCODE out=$dbgTrapOut"

# 5d. qpk.exe
$QpkExe = Join-Path $BinDir "qpk.exe"
$qpkDir = Join-Path $TmpDir "qpk_ws"
New-Item -ItemType Directory -Force -Path (Join-Path $qpkDir "src") | Out-Null
Push-Location $qpkDir
$qpkInit = (& $QpkExe init demo_pkg 2>&1 | Out-String)
Assert-True "qpk init" ($LASTEXITCODE -eq 0 -and (Test-Path "qadav.pkg")) "rc=$LASTEXITCODE"
[System.IO.File]::WriteAllText((Join-Path $qpkDir "src\main.ydv"), "process main() -> int64 { yield 0; }", [System.Text.Encoding]::UTF8)
$qpkLock = (& $QpkExe lock 2>&1 | Out-String)
Assert-True "qpk lock" ($LASTEXITCODE -eq 0 -and (Test-Path "qadav.lock")) "rc=$LASTEXITCODE"
$qpkVerOk = (& $QpkExe verify 2>&1 | Out-String)
Assert-True "qpk verify clean" ($LASTEXITCODE -eq 0 -and $qpkVerOk -match "LOCK VERIFIED") "rc=$LASTEXITCODE"
[System.IO.File]::WriteAllText((Join-Path $qpkDir "src\main.ydv"), "process main() -> int64 { yield 1; }", [System.Text.Encoding]::UTF8)
$qpkVerTamper = (& $QpkExe verify 2>&1 | Out-String)
Assert-True "qpk verify tampered" ($LASTEXITCODE -eq 1 -and $qpkVerTamper -match "LOCK MISMATCH") "rc=$LASTEXITCODE"
[System.IO.File]::WriteAllText((Join-Path $qpkDir "qadav.lock"), "garbage", [System.Text.Encoding]::UTF8)
$qpkVerMalformed = (& $QpkExe verify 2>&1 | Out-String)
Assert-True "qpk verify malformed" ($LASTEXITCODE -eq 1 -and $qpkVerMalformed -match "Malformed") "rc=$LASTEXITCODE"
[System.IO.File]::WriteAllText((Join-Path $qpkDir "qadav.pkg"), "name = `"evil`"`nentry = `"../../secret.ydv`"`n", [System.Text.Encoding]::UTF8)
$qpkTrav = (& $QpkExe lock 2>&1 | Out-String)
Assert-True "qpk path traversal rejection (rc=4)" ($LASTEXITCODE -eq 4) "rc=$LASTEXITCODE out=$qpkTrav"
Pop-Location

# 5e. qadav_build.exe
$QadavBuild = Join-Path $BinDir "qadav_build.exe"
$bldDir = Join-Path $TmpDir "bld_ws"
New-Item -ItemType Directory -Force -Path $bldDir | Out-Null
Push-Location $bldDir
$qbMiss = (& $QadavBuild 2>&1 | Out-String)
Assert-True "qadav_build missing manifest (rc=2)" ($LASTEXITCODE -eq 2) "rc=$LASTEXITCODE"

[System.IO.File]::WriteAllText((Join-Path $bldDir "app.ydv"), "process main() -> int64 { yield 0; }", [System.Text.Encoding]::UTF8)
[System.IO.File]::WriteAllText((Join-Path $bldDir "qadav.toml"), "[package]`nname = `"app`"`nentry = `"app.ydv`"`n", [System.Text.Encoding]::UTF8)
$qbCacheMiss = (& $QadavBuild 2>&1 | Out-String)
Assert-True "qadav_build cache miss (rc=10)" ($LASTEXITCODE -eq 10 -and $qbCacheMiss -match "CACHE MISS") "rc=$LASTEXITCODE"
$qbCacheHit = (& $QadavBuild 2>&1 | Out-String)
Assert-True "qadav_build cache hit (rc=0)" ($LASTEXITCODE -eq 0 -and $qbCacheHit -match "CACHE HIT") "rc=$LASTEXITCODE"
$qbClean = (& $QadavBuild --clean 2>&1 | Out-String)
Assert-True "qadav_build --clean (rc=10)" ($LASTEXITCODE -eq 10) "rc=$LASTEXITCODE"
Pop-Location

$ErrorActionPreference = $prev

# ============================================================================
# 6. COMBINED USER-PROGRAM EXAMPLE (--ir-backend)
# ============================================================================
Write-Host "`n--- [6] Combined User-Program Example (--ir-backend) ---"

$combinedCode = @'
import filesystem;
import json;
import csv;
import string;
import math;
import sha3;

process main() -> int64 {
    text csv_in = "alice,10\nbob,25\n";
    text csv_path = "combined_0e.csv";
    when fs_write_text(csv_path, csv_in) <= 0 { yield 1; }
    text loaded = fs_read_text(csv_path);
    when is_empty_text(loaded) == affirm { yield 2; }

    int64 r2 = csv_next_row(loaded, 0);
    int64 v1 = csv_parse_int_field(loaded, 1);
    int64 sum = v1 + 25;
    int64 p = pow_i64(sum, 2);

    text report = json_stringify_kv2("status", "ok", "score_sq", p);
    when json_validate(report) != 1 { yield 3; }
    when json_get_int(report, "score_sq", 0) != 1225 { yield 4; }

    Sha3Digest dig = sha3_256_bytes(report, str_byte_len(report));
    when dig.w0 == 0 && dig.w1 == 0 { yield 5; }

    fs_delete(csv_path);
    emit "COMBINED_E2E_OK";
    yield 0;
}
'@
Invoke-YdvCase -Name "0E_Combined_User_Program" -Code $combinedCode -IncludeDirs @($StdlibDir, $InternalDir) -ExpectedStdoutContains "COMBINED_E2E_OK" | Out-Null

# ============================================================================
# 7. FUZZING (Malformed JSON / CSV / UTF-8)
# ============================================================================
Write-Host "`n--- [7] Fuzzing Malformed Inputs ---"

$fuzzCode = @'
import json;
import csv;
import string;
declare i64 @VirtualAlloc(i64, i64, i64, i64)
declare i64 @VirtualFree(i64, i64, i64)
declare void @pe_set_byte(i64, i64, i64)

process main() -> int64 {
    // Malformed JSON inputs
    when json_validate("{{{{[[[[") != 0 { yield 1; }
    when json_validate("{\"a\":\"\\uZZZZ\"}") != 0 { yield 2; }
    when json_validate("{\"a\":1,\"b\":}") != 0 { yield 3; }
    when json_get_int("not_json", "x", 99) != 99 { yield 4; }
    when json_arr_len("not_array") != (0 - 1) { yield 5; }

    // Malformed / edge CSV inputs
    int64 out = VirtualAlloc(0, 128, 12288, 4);
    when csv_count_fields(0) != 0 { yield 6; }
    when csv_parse_int_field(0, 0) != 0 { yield 7; }
    when csv_parse_str_field("\"unclosed quote", 0, out, 128) < 0 { yield 8; }
    when csv_parse_str_field("a,b", 99, out, 128) != 0 { yield 9; }
    when csv_next_row(0, 0) != (0 - 1) { yield 10; }
    VirtualFree(out, 0, 32768);

    // Malformed UTF-8 byte patterns
    int64 ubuf = VirtualAlloc(0, 16, 12288, 4);
    pe_set_byte(ubuf, 0, 255); pe_set_byte(ubuf, 1, 254); pe_set_byte(ubuf, 2, 0);
    when utf8_is_valid(ubuf) != 0 { yield 11; }
    pe_set_byte(ubuf, 0, 128); pe_set_byte(ubuf, 1, 0);
    when utf8_is_valid(ubuf) != 0 { yield 12; }
    pe_set_byte(ubuf, 0, 244); pe_set_byte(ubuf, 1, 144); pe_set_byte(ubuf, 2, 128); pe_set_byte(ubuf, 3, 128); pe_set_byte(ubuf, 4, 0);
    when utf8_is_valid(ubuf) != 0 { yield 13; }
    VirtualFree(ubuf, 0, 32768);

    emit "FUZZ_CLEAN_OK";
    yield 0;
}
'@
Invoke-YdvCase -Name "0E_Fuzz_Malformed_Inputs" -Code $fuzzCode -ExpectedStdoutContains "FUZZ_CLEAN_OK" | Out-Null

# ============================================================================
# CLEANUP & SUMMARY
# ============================================================================
Remove-Item $TmpDir -Recurse -Force -ErrorAction SilentlyContinue

Write-Host "`n========================================"
Write-Host "M116 Phase 0E Summary: PASSED=$passed FAILED=$failed"
if ($failed -gt 0) {
    exit 1
}
exit 0
