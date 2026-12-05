$ErrorActionPreference = "Stop"
$Root = (Resolve-Path "$PSScriptRoot\..").Path
Set-Location $Root
$Compiler = Join-Path $Root "bin\qyn_native.exe"
$Stdlib = Join-Path $Root "stdlib"
$Tmp = Join-Path $Root "TMP\m121_bench"
if (Test-Path $Tmp) { Remove-Item $Tmp -Recurse -Force }
New-Item -ItemType Directory -Force -Path $Tmp | Out-Null

# Workload A/B: Normal vs --mem-debug (200k raw byte R/W)
$rawSrc = @'
declare i64 @VirtualAlloc(i64, i64, i64, i64)
declare i64 @VirtualFree(i64, i64, i64)
declare i64 @pe_get_byte(i64, i64)
declare void @pe_set_byte(i64, i64, i64)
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

# Workload C/D: ProvPtr checked pointer-access build (50k checked byte R/W + 500 tracked alloc/free)
$provSrc = @'
import memory;
process main() -> int64 {
    MemTracker t = mem_tracker_new(64);
    ProvPtr p = mem_alloc_prov(t, 4096, 16);
    int64 i = 0;
    int64 sum = 0;
    cycle i < 50000 {
        int64 off = i - (i / 4096) * 4096;
        ProvPtr cur = mem_ptr_offset(p, off);
        mem_ptr_set_byte(t, cur, i - (i / 127) * 127);
        sum = sum + mem_ptr_get_byte(t, cur);
        i = i + 1;
    }
    mem_ptr_free(t, p);
    mem_tracker_destroy(t);
    when sum <= 0 { yield 1; }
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
    Write-Host ("{0,-32} | size={1,7} B | median={2,7:N2} ms | spread=[{3:N2}..{4:N2}] ms | peak_ws={5} B" -f $Label, $sz, $med, $min, $max, $wsMax)
}

$rawYdv = Join-Path $Tmp "raw.ydv"
[System.IO.File]::WriteAllText($rawYdv, $rawSrc, [System.Text.Encoding]::UTF8)
$normExe = Join-Path $Tmp "raw_norm.exe"
$dbgExe = Join-Path $Tmp "raw_dbg.exe"
& $Compiler $rawYdv -I $Stdlib --ir-backend -o $normExe | Out-Null
& $Compiler $rawYdv -I $Stdlib --ir-backend --mem-debug -o $dbgExe | Out-Null

$provYdv = Join-Path $Tmp "prov.ydv"
[System.IO.File]::WriteAllText($provYdv, $provSrc, [System.Text.Encoding]::UTF8)
$provExe = Join-Path $Tmp "prov_norm.exe"
$provDbgExe = Join-Path $Tmp "prov_dbg.exe"
& $Compiler $provYdv -I $Stdlib --ir-backend -o $provExe | Out-Null
& $Compiler $provYdv -I $Stdlib --ir-backend --mem-debug -o $provDbgExe | Out-Null

Write-Host "=== M121 Performance & Memory Overhead (5 runs each) ==="
Measure-Runs -Label "A_Normal (--ir-backend)" -ExePath $normExe -Runs 5
Measure-Runs -Label "B_MemDebug (--mem-debug)" -ExePath $dbgExe -Runs 5
Measure-Runs -Label "C_ProvPtr_Checked (50k)" -ExePath $provExe -Runs 5
Measure-Runs -Label "D_ProvPtr_Plus_MemDebug (50k)" -ExePath $provDbgExe -Runs 5
