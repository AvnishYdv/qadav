$ErrorActionPreference = "Stop"
$Root = (Resolve-Path "$PSScriptRoot\..").Path
Set-Location $Root
$Compiler = Join-Path $Root "bin\qyn_native.exe"
$Stdlib = Join-Path $Root "stdlib"
$Tmp = Join-Path $Root "TMP\m122_lang_bench"
if (Test-Path $Tmp) { Remove-Item $Tmp -Recurse -Force }
New-Item -ItemType Directory -Force -Path $Tmp | Out-Null

# 1. Integer compute loop (50M iterations)
$ydvInt = @'
declare i64 @GetTickCount64()
process main() -> int64 {
    int64 t0 = GetTickCount64();
    int64 i = 0;
    int64 acc = 0;
    cycle i < 50000000 {
        acc = (acc + (i * 3) + 7) ^ (i >> 2);
        i = i + 1;
    }
    int64 t1 = GetTickCount64();
    emit (t1 - t0);
    when acc == 123456789 { yield 1; }
    yield 0;
}
'@

$pyInt = @'
import time
t0 = time.perf_counter()
acc = 0
for i in range(50000000):
    acc = (acc + (i * 3) + 7) ^ (i >> 2)
t1 = time.perf_counter()
print(int((t1 - t0) * 1000))
'@

# 2. AVX2 Dot Product (20,000 x 1024-dim float64)
$ydvAvx = @'
import avx2_ai;
declare i64 @GetTickCount64()
declare i64 @VirtualAlloc(i64, i64, i64, i64)
declare void @pe_set_u64(i64, i64, i64)
process _mk(int64 n) -> array<float64> {
    int64 hdr = VirtualAlloc(0, 32, 12288, 4);
    int64 data = VirtualAlloc(0, (n + 1) * 8, 12288, 4);
    pe_set_u64(hdr, 0, data); pe_set_u64(hdr, 8, n); pe_set_u64(hdr, 16, n);
    yield hdr;
}
process main() -> int64 {
    int64 n = 1024;
    array<float64> a = _mk(n);
    array<float64> b = _mk(n);
    int64 i = 0;
    cycle i < n { a[i] = 1.5; b[i] = 2.0; i = i + 1; }
    int64 t0 = GetTickCount64();
    float64 tot = 0.0;
    int64 r = 0;
    cycle r < 20000 {
        tot = tot + ai_dot_avx2_f64(a, b, n);
        r = r + 1;
    }
    int64 t1 = GetTickCount64();
    emit (t1 - t0);
    when tot <= 0.0 { yield 1; }
    yield 0;
}
'@

$pyAvx = @'
import time
n = 1024
a = [1.5] * n
b = [2.0] * n
t0 = time.perf_counter()
tot = 0.0
for _ in range(20000):
    s = 0.0
    for x, y in zip(a, b):
        s += x * y
    tot += s
t1 = time.perf_counter()
print(int((t1 - t0) * 1000))
'@

# 3. Zero-alloc checked ProvPtr (50,000 byte R/W via mem_set_byte_at/mem_get_byte_at)
$ydvFastProv = @'
import memory;
declare i64 @GetTickCount64()
process main() -> int64 {
    MemTracker t = mem_tracker_new(64);
    ProvPtr p = mem_alloc_prov(t, 4096, 16);
    int64 t0 = GetTickCount64();
    int64 i = 0;
    int64 sum = 0;
    cycle i < 50000 {
        int64 off = i - (i / 4096) * 4096;
        mem_set_byte_at(t, p, off, i - (i / 127) * 127);
        sum = sum + mem_get_byte_at(t, p, off);
        i = i + 1;
    }
    int64 t1 = GetTickCount64();
    mem_ptr_free(t, p);
    mem_tracker_destroy(t);
    emit (t1 - t0);
    when sum <= 0 { yield 1; }
    yield 0;
}
'@

$p1 = Join-Path $Tmp "int.ydv"; [System.IO.File]::WriteAllText($p1, $ydvInt, [System.Text.Encoding]::UTF8)
$e1 = Join-Path $Tmp "int.exe"; & $Compiler $p1 -I $Stdlib --ir-backend -o $e1 | Out-Null
$qIntMs = [int64]((& $e1) | Select-Object -First 1)

$py1 = Join-Path $Tmp "int.py"; [System.IO.File]::WriteAllText($py1, $pyInt, [System.Text.Encoding]::UTF8)
$pyIntMs = [int64]((& python $py1) | Select-Object -First 1)

$p2 = Join-Path $Tmp "avx.ydv"; [System.IO.File]::WriteAllText($p2, $ydvAvx, [System.Text.Encoding]::UTF8)
$e2 = Join-Path $Tmp "avx.exe"; & $Compiler $p2 -I $Stdlib --ir-backend -o $e2 | Out-Null
$qAvxMs = [int64]((& $e2) | Select-Object -First 1)

$py2 = Join-Path $Tmp "avx.py"; [System.IO.File]::WriteAllText($py2, $pyAvx, [System.Text.Encoding]::UTF8)
$pyAvxMs = [int64]((& python $py2) | Select-Object -First 1)

$p3 = Join-Path $Tmp "fast_prov.ydv"; [System.IO.File]::WriteAllText($p3, $ydvFastProv, [System.Text.Encoding]::UTF8)
$e3 = Join-Path $Tmp "fast_prov.exe"; & $Compiler $p3 -I $Stdlib --ir-backend -o $e3 | Out-Null
$psi = New-Object System.Diagnostics.ProcessStartInfo
$psi.FileName = $e3; $psi.UseShellExecute = $false; $psi.RedirectStandardOutput = $true; $psi.CreateNoWindow = $true
$proc = [System.Diagnostics.Process]::Start($psi)
$maxWs = 0
while (-not $proc.HasExited) { try { $proc.Refresh(); if ($proc.PeakWorkingSet64 -gt $maxWs) { $maxWs = $proc.PeakWorkingSet64 } } catch {}; Start-Sleep -Milliseconds 1 }
$proc.WaitForExit()
$fpMs = [int64]($proc.StandardOutput.ReadToEnd().Trim())

Write-Host "=== M122 Qadav vs Python 3.15 & Zero-Alloc Checked ProvPtr ==="
Write-Host ("Int50M   | Qadav={0,5} ms | Python3.15={1,6} ms | Speedup={2}x" -f $qIntMs, $pyIntMs, [math]::Round($pyIntMs / [math]::Max(1, $qIntMs), 2))
Write-Host ("AVX2_20k | Qadav={0,5} ms | Python3.15={1,6} ms | Speedup={2}x" -f $qAvxMs, $pyAvxMs, [math]::Round($pyAvxMs / [math]::Max(1, $qAvxMs), 2))
Write-Host ("FastProv | 50k checked R/W={0,5} ms | peak_ws={1} B (vs 207,597,568 B in M121)" -f $fpMs, $maxWs)
