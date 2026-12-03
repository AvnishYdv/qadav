$ErrorActionPreference = 'Stop'
$Compiler = Join-Path $PSScriptRoot '..\bin\qyn_native.exe'
$StdlibDir = Join-Path $PSScriptRoot '..\stdlib'
$BenchDir = Join-Path $PSScriptRoot '..\tmp_m102_bench'
New-Item -ItemType Directory -Force -Path $BenchDir | Out-Null

function Get-Stats([double[]]$vals) {
    $sorted = $vals | Sort-Object
    $n = $sorted.Count
    $med = if ($n % 2 -eq 1) { $sorted[[int]($n / 2)] } else { ($sorted[$n/2 - 1] + $sorted[$n/2]) / 2.0 }
    $p95Idx = [Math]::Min($n - 1, [int][Math]::Ceiling(0.95 * $n) - 1)
    $p95 = $sorted[$p95Idx]
    $mean = ($sorted | Measure-Object -Average).Average
    $var = 0.0
    foreach ($v in $sorted) { $var += ($v - $mean) * ($v - $mean) }
    $var = $var / $n
    return @{ Median = [Math]::Round($med, 2); P95 = [Math]::Round($p95, 2); Var = [Math]::Round($var, 4) }
}

function Bench-Exe($Name, $Src, $Runs = 5) {
    $ydv = Join-Path $BenchDir "$Name.ydv"
    $exe = Join-Path $BenchDir "$Name.exe"
    Set-Content $ydv $Src -Encoding UTF8
    $swC = [System.Diagnostics.Stopwatch]::StartNew()
    & $Compiler $ydv -I $StdlibDir -o $exe | Out-Null
    $swC.Stop()
    if ($LASTEXITCODE -ne 0) { throw "$Name build rc=$LASTEXITCODE" }
    $times = @()
    for ($i = 0; $i -lt $Runs; $i++) {
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        & $exe | Out-Null
        $sw.Stop()
        if ($LASTEXITCODE -ne 0) { throw "$Name run rc=$LASTEXITCODE" }
        $times += $sw.Elapsed.TotalMilliseconds
    }
    $st = Get-Stats $times
    return [PSCustomObject]@{
        Workload = $Name
        CompileMs = [Math]::Round($swC.Elapsed.TotalMilliseconds, 2)
        MedMs = $st.Median
        P95Ms = $st.P95
        Var = $st.Var
        SizeB = (Get-Item $exe).Length
    }
}

$results = @()

# 1. QRegion 10,000 x 64B allocs + 10 resets
$results += Bench-Exe "QRegion_10k" @"
import memory;
process main() -> int64 {
    QRegion r = region_new(65536);
    int64 outer = 0;
    cycle outer < 10 {
        int64 i = 0;
        cycle i < 1000 { region_alloc(r, 64); i = i + 1; }
        region_reset(r);
        outer = outer + 1;
    }
    region_destroy(r);
    yield 0;
}
"@

# 2. VirtualAlloc + VirtualFree 1,000 cycles
$results += Bench-Exe "VirtualAllocFree_1k" @"
import memory;
process main() -> int64 {
    int64 i = 0;
    cycle i < 1000 {
        int64 p = mem_alloc_bytes(4096);
        mem_free_bytes(p);
        i = i + 1;
    }
    yield 0;
}
"@

# 3. Queue_i64 + Stack_i64 5,000 ops
$results += Bench-Exe "QueueStack_5k" @"
import collections_rt;
process main() -> int64 {
    Queue_i64 q = queue_new(16);
    Stack_i64 s = stack_new(16);
    int64 i = 0;
    cycle i < 5000 { queue_push(q, i); stack_push(s, i); i = i + 1; }
    i = 0;
    cycle i < 5000 { queue_pop_or(q, -1); stack_pop_or(s, -1); i = i + 1; }
    queue_free(q); stack_free(s);
    yield 0;
}
"@

# 4. StrBuilder 5,000 appends
$results += Bench-Exe "StrBuilder_5k" @"
import collections_rt;
process main() -> int64 {
    StrBuilder sb = sb_new(64);
    int64 i = 0;
    cycle i < 5000 { sb_append_cstr(sb, "qadav"); i = i + 1; }
    sb_free(sb);
    yield 0;
}
"@

# 5. JSON parse 5,000 docs
$results += Bench-Exe "JSON_Parse_5k" @"
import json;
process main() -> int64 {
    text doc = "{\"lang\":\"Qadav\",\"ver\":102,\"ok\":true,\"items\":[1,2,3]}";
    int64 i = 0;
    int64 sum = 0;
    cycle i < 5000 {
        sum = sum + json_validate(doc) + json_get_int(doc, "ver", 0);
        i = i + 1;
    }
    when sum > 0 { yield 0; }
    yield 1;
}
"@

# 6. CSV parse 5,000 rows
$results += Bench-Exe "CSV_Parse_5k" @"
import csv;
process main() -> int64 {
    text row = "10,20,30,40";
    int64 i = 0;
    int64 sum = 0;
    cycle i < 5000 {
        sum = sum + csv_parse_int_field(row, 2, 0);
        i = i + 1;
    }
    when sum == 150000 { yield 0; }
    yield 1;
}
"@

# 7. Parallel 1-thread vs 4-thread atomic_add64 (400k total ops)
$results += Bench-Exe "Threads_1x400k" @"
declare i64 @atomic_add64(i64, i64)
declare i64 @VirtualAlloc(i64, i64, i64, i64)
process main() -> int64 {
    int64 cnt = VirtualAlloc(0, 64, 12288, 4);
    int64 i = 0;
    cycle i < 400000 { atomic_add64(cnt, 1); i = i + 1; }
    when atomic_add64(cnt, 0) == 400000 { yield 0; }
    yield 1;
}
"@

$results += Bench-Exe "Threads_4x100k" @"
declare i64 @CreateThread(i64, i64, i64, i64, i64, i64)
declare i64 @WaitForSingleObject(i64, i64)
declare i64 @CloseHandle(i64)
declare i64 @atomic_add64(i64, i64)
declare i64 @VirtualAlloc(i64, i64, i64, i64)
process w(int64 p) -> int64 {
    int64 i = 0;
    cycle i < 100000 { atomic_add64(p, 1); i = i + 1; }
    yield 0;
}
process main() -> int64 {
    int64 cnt = VirtualAlloc(0, 64, 12288, 4);
    int64 tid = VirtualAlloc(0, 32, 12288, 4);
    int64 h0 = CreateThread(0, 0, fn_addr(w), cnt, 0, tid);
    int64 h1 = CreateThread(0, 0, fn_addr(w), cnt, 0, tid);
    int64 h2 = CreateThread(0, 0, fn_addr(w), cnt, 0, tid);
    int64 h3 = CreateThread(0, 0, fn_addr(w), cnt, 0, tid);
    WaitForSingleObject(h0, -1); CloseHandle(h0);
    WaitForSingleObject(h1, -1); CloseHandle(h1);
    WaitForSingleObject(h2, -1); CloseHandle(h2);
    WaitForSingleObject(h3, -1); CloseHandle(h3);
    when atomic_add64(cnt, 0) == 400000 { yield 0; }
    yield 1;
}
"@

$results | Format-Table -AutoSize
Remove-Item -Recurse -Force $BenchDir -ErrorAction SilentlyContinue
