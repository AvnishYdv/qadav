$ErrorActionPreference = 'Stop'
$Compiler = Join-Path $PSScriptRoot '..\bin\qyn_native.exe'
$BenchDir = Join-Path $PSScriptRoot '..\tmp_m101_bench'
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

function Measure-Proc($Exe, $ArgList, $Runs = 5) {
    $times = @()
    $cpus = @()
    $rams = @()
    for ($i = 0; $i -lt $Runs; $i++) {
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        $p = if ($ArgList -and $ArgList.Count -gt 0) {
            Start-Process -FilePath $Exe -ArgumentList $ArgList -NoNewWindow -PassThru -Wait
        } else {
            Start-Process -FilePath $Exe -NoNewWindow -PassThru -Wait
        }
        $sw.Stop()
        if ($p.ExitCode -ne 0) { throw "$Exe exited with $($p.ExitCode)" }
        $times += $sw.Elapsed.TotalMilliseconds
        $cpus += $p.TotalProcessorTime.TotalMilliseconds
        $rams += [Math]::Round($p.PeakWorkingSet64 / 1MB, 2)
    }
    $ts = Get-Stats $times
    $cs = Get-Stats $cpus
    $rs = Get-Stats $rams
    return @{ MedMs = $ts.Median; P95Ms = $ts.P95; VarMs = $ts.Var; CpuMedMs = $cs.Median; RamMedMB = $rs.Median }
}

# 1. Qadav Compile + Incremental Compile + Peak Compiler RAM
$qIntSrc = @"
process work(int64 n) -> int64 {
    int64 s = 0;
    int64 i = 0;
    cycle i < n {
        int64 dead_x = i * 19 + 5;
        int64 t = (i * 8) + (i * 1) + 0;
        when 2 + 2 == 4 {
            s = s + (t ^ 0);
        } otherwise {
            s = s + 999;
        }
        i = i + 1;
    }
    yield s;
}
process main() -> int64 {
    int64 r = work(2000000);
    when r > 0 { yield 0; }
    yield 1;
}
"@
$qIntYdv = Join-Path $BenchDir 'bench_int.ydv'
Set-Content $qIntYdv $qIntSrc -Encoding UTF8
$qIntNo = Join-Path $BenchDir 'bench_int_noopt.exe'
$qIntOpt = Join-Path $BenchDir 'bench_int_opt.exe'

$bNo = Measure-Proc $Compiler @($qIntYdv, '--no-opt', '-o', $qIntNo) 5
$bOpt = Measure-Proc $Compiler @($qIntYdv, '-o', $qIntOpt) 5
# Incremental compile (warm .qcache)
& $Compiler $qIntYdv '--incremental' -o $qIntOpt | Out-Null
$bInc = Measure-Proc $Compiler @($qIntYdv, '--incremental', '-o', $qIntOpt) 5

$rNo = Measure-Proc $qIntNo @() 5
$rOpt = Measure-Proc $qIntOpt @() 5

# 2. Float64 XMM workload
$qF64Src = @"
process main() -> int64 {
    float64 acc = 0.0;
    float64 step = 0.0001;
    int64 i = 0;
    cycle i < 2000000 {
        acc = acc + (step * 1.5);
        i = i + 1;
    }
    when acc > 100.0 { yield 0; }
    yield 1;
}
"@
$qF64Ydv = Join-Path $BenchDir 'bench_f64.ydv'
Set-Content $qF64Ydv $qF64Src -Encoding UTF8
$qF64Exe = Join-Path $BenchDir 'bench_f64.exe'
$bF64 = Measure-Proc $Compiler @($qF64Ydv, '-o', $qF64Exe) 5
$rF64 = Measure-Proc $qF64Exe @() 5

# 3. Tensor2D matmul workload (10,000 2x2 matmuls)
$qTenSrc = @"
import tensor_ir;
process main() -> int64 {
    array<float64> ba = [1.0, 2.0, 3.0, 4.0];
    array<float64> bb = [5.0, 6.0, 7.0, 8.0];
    array<float64> bc = [0.0, 0.0, 0.0, 0.0];
    Tensor2D a = tensor2d_from_arr(2, 2, ba);
    Tensor2D b = tensor2d_from_arr(2, 2, bb);
    Tensor2D c = tensor2d_from_arr(2, 2, bc);
    int64 k = 0;
    cycle k < 10000 {
        tensor2d_matmul_into(a, b, c);
        k = k + 1;
    }
    float64 v = tensor2d_get(c, 1, 1);
    when v > 49.0 { yield 0; }
    yield 1;
}
"@
$qTenYdv = Join-Path $BenchDir 'bench_ten.ydv'
Set-Content $qTenYdv $qTenSrc -Encoding UTF8
$qTenExe = Join-Path $BenchDir 'bench_ten.exe'
$bTen = Measure-Proc $Compiler @($qTenYdv, '-o', $qTenExe) 5
$rTen = Measure-Proc $qTenExe @() 5

# 4. File I/O workload (64 KB write + read roundtrip via KERNEL32 FFI)
$qIoSrc = @"
declare i64 @CreateFileA(i64, i64, i64, i64, i64, i64, i64)
declare i64 @WriteFile(i64, i64, i64, i64, i64)
declare i64 @ReadFile(i64, i64, i64, i64, i64)
declare i64 @CloseHandle(i64)
declare i64 @DeleteFileA(i64)
declare i64 @VirtualAlloc(i64, i64, i64, i64)

process main() -> int64 {
    int64 buf = VirtualAlloc(0, 65536, 12288, 4);
    int64 nr = VirtualAlloc(0, 16, 12288, 4);
    int64 h = CreateFileA("m101_io_bench.tmp", 1073741824, 0, 0, 2, 128, 0);
    WriteFile(h, buf, 65536, nr, 0);
    CloseHandle(h);
    int64 h2 = CreateFileA("m101_io_bench.tmp", -2147483648, 1, 0, 3, 128, 0);
    ReadFile(h2, buf, 65536, nr, 0);
    CloseHandle(h2);
    DeleteFileA("m101_io_bench.tmp");
    yield 0;
}
"@
$qIoYdv = Join-Path $BenchDir 'bench_io.ydv'
Set-Content $qIoYdv $qIoSrc -Encoding UTF8
$qIoExe = Join-Path $BenchDir 'bench_io.exe'
$bIo = Measure-Proc $Compiler @($qIoYdv, '-o', $qIoExe) 5
$rIo = Measure-Proc $qIoExe @() 5

# 5. Comparison Languages on Integer Loop (2M iters)
$cSrc = @"
#include <stdint.h>
int64_t work(int64_t n) {
    int64_t s = 0;
    for (int64_t i = 0; i < n; i++) {
        int64_t t = (i * 8) + i;
        s += t;
    }
    return s;
}
int main(void) { return work(2000000) > 0 ? 0 : 1; }
"@
$cFile = Join-Path $BenchDir 'cmp.c'; Set-Content $cFile $cSrc -Encoding ASCII
$cExe = Join-Path $BenchDir 'cmp_c.exe'
$rsSrc = @"
fn work(n: i64) -> i64 {
    let mut s: i64 = 0;
    let mut i: i64 = 0;
    while i < n { let t = (i * 8) + i; s = s.wrapping_add(t); i += 1; }
    s
}
fn main() { if work(2_000_000) <= 0 { std::process::exit(1); } }
"@
$rsFile = Join-Path $BenchDir 'cmp.rs'; Set-Content $rsFile $rsSrc -Encoding ASCII
$rsExe = Join-Path $BenchDir 'cmp_rs.exe'

$goSrc = @"
package main
import "os"
func work(n int64) int64 {
    var s, i int64
    for i = 0; i < n; i++ { t := (i * 8) + i; s += t }
    return s
}
func main() { if work(2000000) <= 0 { os.Exit(1) } }
"@
$goFile = Join-Path $BenchDir 'cmp.go'; Set-Content $goFile $goSrc -Encoding ASCII
$goExe = Join-Path $BenchDir 'cmp_go.exe'

$pySrc = @"
def work(n):
    s = 0
    for i in range(n):
        s += (i * 8) + i
    return s
raise SystemExit(0 if work(2000000) > 0 else 1)
"@
$pyFile = Join-Path $BenchDir 'cmp.py'; Set-Content $pyFile $pySrc -Encoding ASCII

$rows = @(
    [PSCustomObject]@{ Case='Qadav --no-opt (Int 2M)'; CompileMedMs=$bNo.MedMs; CompileRamMB=$bNo.RamMedMB; RunMedMs=$rNo.MedMs; RunP95Ms=$rNo.P95Ms; RunVar=$rNo.VarMs; CpuMedMs=$rNo.CpuMedMs; SizeB=(Get-Item $qIntNo).Length }
    [PSCustomObject]@{ Case='Qadav M101 Opt (Int 2M)'; CompileMedMs=$bOpt.MedMs; CompileRamMB=$bOpt.RamMedMB; RunMedMs=$rOpt.MedMs; RunP95Ms=$rOpt.P95Ms; RunVar=$rOpt.VarMs; CpuMedMs=$rOpt.CpuMedMs; SizeB=(Get-Item $qIntOpt).Length }
    [PSCustomObject]@{ Case='Qadav --incremental (Int 2M)'; CompileMedMs=$bInc.MedMs; CompileRamMB=$bInc.RamMedMB; RunMedMs=$rOpt.MedMs; RunP95Ms=$rOpt.P95Ms; RunVar=$rOpt.VarMs; CpuMedMs=$rOpt.CpuMedMs; SizeB=(Get-Item $qIntOpt).Length }
    [PSCustomObject]@{ Case='Qadav M101 Opt (Float64 2M)'; CompileMedMs=$bF64.MedMs; CompileRamMB=$bF64.RamMedMB; RunMedMs=$rF64.MedMs; RunP95Ms=$rF64.P95Ms; RunVar=$rF64.VarMs; CpuMedMs=$rF64.CpuMedMs; SizeB=(Get-Item $qF64Exe).Length }
    [PSCustomObject]@{ Case='Qadav M101 Opt (Tensor2D 10k)'; CompileMedMs=$bTen.MedMs; CompileRamMB=$bTen.RamMedMB; RunMedMs=$rTen.MedMs; RunP95Ms=$rTen.P95Ms; RunVar=$rTen.VarMs; CpuMedMs=$rTen.CpuMedMs; SizeB=(Get-Item $qTenExe).Length }
    [PSCustomObject]@{ Case='Qadav M101 Opt (FileIO 64KB)'; CompileMedMs=$bIo.MedMs; CompileRamMB=$bIo.RamMedMB; RunMedMs=$rIo.MedMs; RunP95Ms=$rIo.P95Ms; RunVar=$rIo.VarMs; CpuMedMs=$rIo.CpuMedMs; SizeB=(Get-Item $qIoExe).Length }
)

try {
    $bClang = Measure-Proc 'clang' @('-O2', $cFile, '-o', $cExe) 5
    $rClang = Measure-Proc $cExe @() 5
    $rows += [PSCustomObject]@{ Case='Clang -O2 (Int 2M)'; CompileMedMs=$bClang.MedMs; CompileRamMB=$bClang.RamMedMB; RunMedMs=$rClang.MedMs; RunP95Ms=$rClang.P95Ms; RunVar=$rClang.VarMs; CpuMedMs=$rClang.CpuMedMs; SizeB=(Get-Item $cExe).Length }
} catch { Write-Host "[SKIP] Clang -O2: $_" }

try {
    $bRust = Measure-Proc 'rustc' @('-O', $rsFile, '-o', $rsExe) 5
    $rRust = Measure-Proc $rsExe @() 5
    $rows += [PSCustomObject]@{ Case='Rustc -O (Int 2M)'; CompileMedMs=$bRust.MedMs; CompileRamMB=$bRust.RamMedMB; RunMedMs=$rRust.MedMs; RunP95Ms=$rRust.P95Ms; RunVar=$rRust.VarMs; CpuMedMs=$rRust.CpuMedMs; SizeB=(Get-Item $rsExe).Length }
} catch { Write-Host "[SKIP] Rustc -O: $_" }

try {
    $bGo = Measure-Proc 'go' @('build', '-o', $goExe, $goFile) 5
    $rGo = Measure-Proc $goExe @() 5
    $rows += [PSCustomObject]@{ Case='Go build (Int 2M)'; CompileMedMs=$bGo.MedMs; CompileRamMB=$bGo.RamMedMB; RunMedMs=$rGo.MedMs; RunP95Ms=$rGo.P95Ms; RunVar=$rGo.VarMs; CpuMedMs=$rGo.CpuMedMs; SizeB=(Get-Item $goExe).Length }
} catch { Write-Host "[SKIP] Go build: $_" }

try {
    $rPy = Measure-Proc 'python' @($pyFile) 5
    $rows += [PSCustomObject]@{ Case='Python 3.15 (Int 2M)'; CompileMedMs=0; CompileRamMB=0; RunMedMs=$rPy.MedMs; RunP95Ms=$rPy.P95Ms; RunVar=$rPy.VarMs; CpuMedMs=$rPy.CpuMedMs; SizeB=0 }
} catch { Write-Host "[SKIP] Python: $_" }

$rows | Format-Table -AutoSize
Remove-Item -Recurse -Force $BenchDir -ErrorAction SilentlyContinue
Remove-Item -Force "$qIntYdv.qcache" -ErrorAction SilentlyContinue
