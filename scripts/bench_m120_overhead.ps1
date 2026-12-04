$ErrorActionPreference = "Stop"
$Root = (Resolve-Path "$PSScriptRoot\..").Path
Set-Location $Root
$Compiler = Join-Path $Root "bin\qyn_native.exe"
$Stdlib = Join-Path $Root "stdlib"
$Tmp = Join-Path $Root "TMP\m120_bench"
if (Test-Path $Tmp) { Remove-Item $Tmp -Recurse -Force }
New-Item -ItemType Directory -Force -Path $Tmp | Out-Null

# Representative workload 1: Normal vs --mem-debug compilation & execution (JSON-like / array + memory ops)
$repSrc = @'
import memory;
process main() -> int64 {
    int64 buf = VirtualAlloc(0, 4096, 12288, 4);
    int64 i = 0;
    int64 sum = 0;
    cycle i < 200000 {
        int64 off = i - (i / 4096) * 4096;
        pe_set_byte(buf, off, i - (i / 127) * 127);
        sum = sum + pe_get_byte(buf, off);
        i = i + 1;
    }
    VirtualFree(buf, 0, 32768);
    when sum <= 0 { yield 1; }
    yield 0;
}
'@

# Workload 2: Untracked mem_alloc_bytes/mem_free_bytes vs Tracked MemTracker
$allocBaselineSrc = @'
import memory;
process main() -> int64 {
    int64 i = 0;
    cycle i < 1000 {
        int64 p = mem_alloc_bytes(256);
        pe_set_byte(p, 0, 1);
        mem_free_bytes(p);
        i = i + 1;
    }
    yield 0;
}
'@

$allocTrackedSrc = @'
import memory;
process main() -> int64 {
    MemTracker t = mem_tracker_new(1024);
    int64 i = 0;
    cycle i < 1000 {
        int64 p = mem_alloc_tracked(t, 256, 16);
        pe_set_byte(p, 0, 1);
        mem_free_tracked(t, p);
        i = i + 1;
    }
    mem_tracker_destroy(t);
    yield 0;
}
'@

function Measure-Runs {
    param([string]$Label, [string]$ExePath, [int]$Runs = 5)
    $times = @()
    $peakWs = @()
    for ($r = 0; $r -lt $Runs; $r++) {
        $psi = New-Object System.Diagnostics.ProcessStartInfo
        $psi.FileName = $ExePath
        $psi.UseShellExecute = $false
        $psi.CreateNoWindow = $true
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        $p = [System.Diagnostics.Process]::Start($psi)
        $maxWs = 0
        while (-not $p.HasExited) {
            try {
                $p.Refresh()
                if ($p.PeakWorkingSet64 -gt $maxWs) { $maxWs = $p.PeakWorkingSet64 }
            } catch {}
            Start-Sleep -Milliseconds 1
        }
        $p.WaitForExit()
        $sw.Stop()
        if ($p.ExitCode -ne 0) { throw "$Label exited with $($p.ExitCode)" }
        $times += $sw.Elapsed.TotalMilliseconds
        $peakWs += $maxWs
    }
    $sorted = $times | Sort-Object
    $med = $sorted[[int]($Runs / 2)]
    $min = $sorted[0]
    $max = $sorted[$Runs - 1]
    $wsMax = ($peakWs | Measure-Object -Maximum).Maximum
    $sz = (Get-Item $ExePath).Length
    Write-Host ("{0,-28} | size={1,7} B | median={2,7:N2} ms | range=[{3:N2}..{4:N2}] ms | peak_ws={5} B" -f $Label, $sz, $med, $min, $max, $wsMax)
}

$repYdv = Join-Path $Tmp "rep.ydv"
[System.IO.File]::WriteAllText($repYdv, $repSrc, [System.Text.Encoding]::UTF8)
$repNormExe = Join-Path $Tmp "rep_norm.exe"
$repDbgExe = Join-Path $Tmp "rep_dbg.exe"
& $Compiler $repYdv -I $Stdlib --ir-backend -o $repNormExe | Out-Null
& $Compiler $repYdv -I $Stdlib --ir-backend --mem-debug -o $repDbgExe | Out-Null

$abYdv = Join-Path $Tmp "alloc_base.ydv"
[System.IO.File]::WriteAllText($abYdv, $allocBaselineSrc, [System.Text.Encoding]::UTF8)
$abExe = Join-Path $Tmp "alloc_base.exe"
& $Compiler $abYdv -I $Stdlib --ir-backend -o $abExe | Out-Null

$atYdv = Join-Path $Tmp "alloc_trk.ydv"
[System.IO.File]::WriteAllText($atYdv, $allocTrackedSrc, [System.Text.Encoding]::UTF8)
$atExe = Join-Path $Tmp "alloc_trk.exe"
& $Compiler $atYdv -I $Stdlib --ir-backend -o $atExe | Out-Null

Write-Host "=== M120 Performance & Resource Overhead (5 runs each) ==="
Measure-Runs -Label "Rep_Normal (--ir-backend)" -ExePath $repNormExe -Runs 5
Measure-Runs -Label "Rep_Instrumented (--mem-debug)" -ExePath $repDbgExe -Runs 5
Measure-Runs -Label "Alloc_Baseline (1000x)" -ExePath $abExe -Runs 5
Measure-Runs -Label "Alloc_MemTracker (1000x)" -ExePath $atExe -Runs 5
