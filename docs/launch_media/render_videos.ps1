<#
.SYNOPSIS
  Deterministic generator for Qadav 3.0.0's 10 launch-evidence MP4 videos.
.PREREQUISITES
  - Windows PowerShell 5.1 with .NET System.Drawing
  - ffmpeg and ffprobe on PATH
  - Fresh raw logs present in docs/launch_media/raw_logs/ (01..10)
  - Fresh GUI window captures present in docs/launch_media/screenshots/
.NOTES
  - Fails fast if any required raw log or screenshot is missing (never reuses stale missing assets).
  - Parses QNMF-v8 scaling chart values directly from raw_logs/02_qnmf_v8.txt.
  - Uses bitexact ffmpeg encoding flags and removes temp frames in a finally block.
  - Writes docs/launch_media/MEDIA_SHA256_MANIFEST.txt after rendering.
#>
param(
    [string]$MediaRoot = "docs\launch_media"
)
$ErrorActionPreference = "Stop"
Add-Type -AssemblyName System.Drawing

foreach ($tool in @("ffmpeg", "ffprobe")) {
    if (-not (Get-Command $tool -ErrorAction SilentlyContinue)) {
        throw "Required tool missing on PATH: $tool"
    }
}

$logDir  = Join-Path $MediaRoot "raw_logs"
$shotDir = Join-Path $MediaRoot "screenshots"
$outDir  = Join-Path $MediaRoot "videos"
New-Item -ItemType Directory -Force -Path $outDir | Out-Null

# Strict input presence checks (fail fast rather than emitting fake/stale slides)
$reqLogs = @(
    "01_bootstrap.txt", "01_doctor.txt", "02_qnmf_v8.txt", "03_qnfw_v3.txt",
    "04_utf8_bpe.txt", "05_vulkan_matmul.txt", "05_vulkan_vec.txt",
    "06_qnmf_agent_unlearning_ecra.txt", "07_patents_25.txt",
    "08_memory_safety_concurrency.txt", "09_gui_capture_log.txt", "09_file_viewer_unicode_test.txt",
    "10_toolchain_tls_log.txt"
)
foreach ($rl in $reqLogs) {
    $p = Join-Path $logDir $rl
    if (-not (Test-Path $p) -or (Get-Item $p).Length -eq 0) { throw "Missing or empty raw log: $p" }
}
$reqShots = @("ui_qadav_ide.png", "ui_neural_studio.png", "ui_file_viewer.png")
foreach ($rs in $reqShots) {
    $p = Join-Path $shotDir $rs
    if (-not (Test-Path $p) -or (Get-Item $p).Length -lt 1000) { throw "Missing or invalid screenshot: $p" }
}

$tmpRoot = Join-Path $env:TEMP ("qadav_vid_det_" + [Guid]::NewGuid().ToString("N"))
New-Item -ItemType Directory -Force -Path $tmpRoot | Out-Null

function New-Canvas([int]$w=1280, [int]$h=720) {
    $bmp = New-Object System.Drawing.Bitmap($w, $h)
    $g = [System.Drawing.Graphics]::FromImage($bmp)
    $g.SmoothingMode = [System.Drawing.Drawing2D.SmoothingMode]::AntiAlias
    $g.TextRenderingHint = [System.Drawing.Text.TextRenderingHint]::ClearTypeGridFit
    $bg = New-Object System.Drawing.Drawing2D.LinearGradientBrush(
        (New-Object System.Drawing.Point(0,0)),
        (New-Object System.Drawing.Point($w,$h)),
        [System.Drawing.Color]::FromArgb(255, 11, 18, 32),
        [System.Drawing.Color]::FromArgb(255, 20, 32, 54))
    $g.FillRectangle($bg, 0, 0, $w, $h)
    $bg.Dispose()
    return @{ bmp=$bmp; g=$g }
}

function Draw-Header($g, [string]$badge, [string]$title, [string]$subtitle, [int]$r, [int]$gg, [int]$b) {
    $accent = [System.Drawing.Color]::FromArgb(255, $r, $gg, $b)
    $accBrush = New-Object System.Drawing.SolidBrush($accent)
    $g.FillRectangle($accBrush, 0, 0, 1280, 6)
    $pillBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(55, $r, $gg, $b))
    $g.FillRectangle($pillBrush, 56, 36, 380, 34)
    $fBadge = New-Object System.Drawing.Font("Segoe UI", 12, [System.Drawing.FontStyle]::Bold)
    $fTitle = New-Object System.Drawing.Font("Segoe UI", 30, [System.Drawing.FontStyle]::Bold)
    $fSub = New-Object System.Drawing.Font("Segoe UI", 15, [System.Drawing.FontStyle]::Regular)
    $muted = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 168, 184, 208))
    $g.DrawString($badge, $fBadge, $accBrush, 68, 42)
    $g.DrawString($title, $fTitle, [System.Drawing.Brushes]::White, 56, 82)
    $g.DrawString($subtitle, $fSub, $muted, 56, 138)
    $fBadge.Dispose(); $fTitle.Dispose(); $fSub.Dispose(); $accBrush.Dispose(); $pillBrush.Dispose(); $muted.Dispose()
}

function Draw-Footer($g, [string]$left, [string]$right) {
    $bar = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(220, 8, 13, 24))
    $g.FillRectangle($bar, 0, 676, 1280, 44)
    $f = New-Object System.Drawing.Font("Consolas", 11, [System.Drawing.FontStyle]::Regular)
    $c = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 138, 160, 190))
    $g.DrawString($left, $f, $c, 56, 688)
    $sf = New-Object System.Drawing.StringFormat
    $sf.Alignment = [System.Drawing.StringAlignment]::Far
    $g.DrawString($right, $f, $c, (New-Object System.Drawing.RectangleF(600, 688, 624, 24)), $sf)
    $bar.Dispose(); $f.Dispose(); $c.Dispose(); $sf.Dispose()
}

function Draw-Terminal($g, [int]$x, [int]$y, [int]$w, [int]$h, [string]$termTitle, [string[]]$lines, [int]$showCount) {
    $bg = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(245, 7, 11, 18))
    $border = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 48, 72, 108), 2)
    $hdr = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 22, 32, 48))
    $g.FillRectangle($bg, $x, $y, $w, $h)
    $g.FillRectangle($hdr, $x, $y, $w, 34)
    $g.DrawRectangle($border, $x, $y, $w, $h)
    $g.FillEllipse([System.Drawing.Brushes]::IndianRed, $x + 14, $y + 11, 11, 11)
    $g.FillEllipse([System.Drawing.Brushes]::Goldenrod, $x + 32, $y + 11, 11, 11)
    $g.FillEllipse([System.Drawing.Brushes]::MediumSeaGreen, $x + 50, $y + 11, 11, 11)
    $ft = New-Object System.Drawing.Font("Consolas", 11, [System.Drawing.FontStyle]::Bold)
    $g.DrawString($termTitle, $ft, [System.Drawing.Brushes]::LightSteelBlue, $x + 74, $y + 8)
    $fc = New-Object System.Drawing.Font("Consolas", 11.2, [System.Drawing.FontStyle]::Regular)
    $lim = [Math]::Min($showCount, $lines.Count)
    $ly = $y + 46
    for ($i = 0; $i -lt $lim; $i++) {
        $ln = $lines[$i]
        $col = [System.Drawing.Color]::FromArgb(255, 210, 225, 242)
        if ($ln -match 'PASS|OK|VERIFIED|RC=0|MATCH|100') { $col = [System.Drawing.Color]::FromArgb(255, 92, 232, 154) }
        elseif ($ln -match 'FAIL|ERROR|TAMPER|NOTE:') { $col = [System.Drawing.Color]::FromArgb(255, 255, 196, 96) }
        elseif ($ln -match '^===|^#|^\$ ') { $col = [System.Drawing.Color]::FromArgb(255, 108, 196, 255) }
        $cb = New-Object System.Drawing.SolidBrush($col)
        if ($ln.Length -gt 88) { $ln = $ln.Substring(0, 88) }
        $g.DrawString($ln, $fc, $cb, $x + 18, $ly)
        $cb.Dispose()
        $ly += 22
        if ($ly -gt ($y + $h - 24)) { break }
    }
    $bg.Dispose(); $border.Dispose(); $hdr.Dispose(); $ft.Dispose(); $fc.Dispose()
}

function Draw-Card($g, [int]$x, [int]$y, [int]$w, [int]$h, [string]$title, [string[]]$bullets, [int]$r, [int]$gg, [int]$b) {
    $bg = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(230, 17, 27, 46))
    $border = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, $r, $gg, $b), 2)
    $g.FillRectangle($bg, $x, $y, $w, $h)
    $g.DrawRectangle($border, $x, $y, $w, $h)
    $ft = New-Object System.Drawing.Font("Segoe UI", 16, [System.Drawing.FontStyle]::Bold)
    $fb = New-Object System.Drawing.Font("Segoe UI", 13, [System.Drawing.FontStyle]::Regular)
    $acc = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, $r, $gg, $b))
    $g.DrawString($title, $ft, $acc, $x + 20, $y + 16)
    $by = $y + 54
    foreach ($bl in $bullets) {
        [float]$rx = $x + 20; [float]$ry = $by; [float]$rw = $w - 40; [float]$rh = 56
        $rect = New-Object System.Drawing.RectangleF($rx, $ry, $rw, $rh)
        $g.DrawString($bl, $fb, [System.Drawing.Brushes]::WhiteSmoke, $rect)
        $by += 44
    }
    $bg.Dispose(); $border.Dispose(); $ft.Dispose(); $fb.Dispose(); $acc.Dispose()
}

function Draw-ImageFit($g, [string]$imgPath, [int]$x, [int]$y, [int]$w, [int]$h, [string]$caption) {
    $img = [System.Drawing.Image]::FromFile((Resolve-Path $imgPath))
    $scale = [Math]::Min($w / $img.Width, ($h - 32) / $img.Height)
    $dw = [int]($img.Width * $scale); $dh = [int]($img.Height * $scale)
    $dx = $x + [int](($w - $dw) / 2); $dy = $y + [int](($h - 32 - $dh) / 2)
    $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 76, 132, 220), 2)
    $g.FillRectangle([System.Drawing.Brushes]::Black, $dx - 3, $dy - 3, $dw + 6, $dh + 6)
    $g.DrawImage($img, $dx, $dy, $dw, $dh)
    $g.DrawRectangle($pen, $dx - 3, $dy - 3, $dw + 6, $dh + 6)
    $fc = New-Object System.Drawing.Font("Segoe UI", 12, [System.Drawing.FontStyle]::Bold)
    $g.DrawString($caption, $fc, [System.Drawing.Brushes]::LightSkyBlue, $dx, $dy + $dh + 8)
    $img.Dispose(); $pen.Dispose(); $fc.Dispose()
}

function Draw-BarChart($g, [int]$x, [int]$y, [int]$w, [int]$h, [string]$title, [string[]]$labels, [double[]]$vals, [double]$maxVal, [string]$unit, [int]$r, [int]$gg, [int]$b) {
    $bg = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(230, 14, 22, 38))
    $pen = New-Object System.Drawing.Pen([System.Drawing.Color]::FromArgb(255, 52, 82, 128), 2)
    $g.FillRectangle($bg, $x, $y, $w, $h); $g.DrawRectangle($pen, $x, $y, $w, $h)
    $ft = New-Object System.Drawing.Font("Segoe UI", 14, [System.Drawing.FontStyle]::Bold)
    $fl = New-Object System.Drawing.Font("Consolas", 11, [System.Drawing.FontStyle]::Regular)
    $g.DrawString($title, $ft, [System.Drawing.Brushes]::White, $x + 18, $y + 12)
    $barBrush = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, $r, $gg, $b))
    $by = $y + 54; $maxBarW = $w - 260
    for ($i = 0; $i -lt $labels.Count; $i++) {
        $bw = [int]([Math]::Max(8, ($vals[$i] / $maxVal) * $maxBarW))
        $g.DrawString($labels[$i], $fl, [System.Drawing.Brushes]::LightSteelBlue, $x + 18, $by + 4)
        $g.FillRectangle($barBrush, $x + 155, $by, $bw, 26)
        $g.DrawString(("{0:N1} {1}" -f $vals[$i], $unit), $fl, [System.Drawing.Brushes]::White, $x + 165 + $bw, $by + 4)
        $by += 44
    }
    $bg.Dispose(); $pen.Dispose(); $ft.Dispose(); $fl.Dispose(); $barBrush.Dispose()
}

function Load-CleanLines([string]$name, [int]$max=18) {
    $path = Join-Path $logDir $name
    $arr = Get-Content $path -Encoding UTF8 | Where-Object { $_.Trim().Length -gt 0 } | Select-Object -First $max
    return @($arr)
}

function Render-Video([string]$fileName, [string]$badge, [string]$title, [string]$subtitle, [int[]]$rgb, [string[]]$problemPoints, [string[]]$solutionPoints, [string]$termTitle, [string[]]$termLines, [string]$shotPath, [string]$shotCaption, [hashtable]$chart=$null, [object[]]$extraShots=$null, [string]$honestNote="") {
    $vdir = Join-Path $tmpRoot ($fileName -replace '\.mp4$','')
    New-Item -ItemType Directory -Force -Path $vdir | Out-Null
    $script:frameIdx = 0
    $saveFrame = {
        param($bmp, [int]$repeat=1)
        for ($k=0; $k -lt $repeat; $k++) {
            $script:frameIdx++
            $bmp.Save((Join-Path $vdir ("f_{0:D4}.png" -f $script:frameIdx)), [System.Drawing.Imaging.ImageFormat]::Png)
        }
    }
    $footerL = "QADAV 3.0.0 (.ydv)  |  github.com/AvnishYdv/qadav  |  Branch: ecosystem-hardening"
    $footerR = "Pure .ydv (EXT_CORE_FILES=0)  |  Local Evidence Package"

    $c = New-Canvas
    Draw-Header $c.g $badge $title $subtitle $rgb[0] $rgb[1] $rgb[2]
    Draw-Card $c.g 56 196 566 360 "WHY THIS WAS BUILT" $problemPoints 255 120 120
    Draw-Card $c.g 658 196 566 360 "QADAV SOLUTION" $solutionPoints $rgb[0] $rgb[1] $rgb[2]
    if ($honestNote -ne "") {
        $fn = New-Object System.Drawing.Font("Segoe UI", 12, [System.Drawing.FontStyle]::Italic)
        $gc = New-Object System.Drawing.SolidBrush([System.Drawing.Color]::FromArgb(255, 255, 212, 118))
        $c.g.DrawString("Scope Note: $honestNote", $fn, $gc, 56, 586)
        $fn.Dispose(); $gc.Dispose()
    }
    Draw-Footer $c.g $footerL $footerR
    & $saveFrame $c.bmp 12
    $c.g.Dispose(); $c.bmp.Dispose()

    $steps = [Math]::Max(6, [Math]::Min(18, $termLines.Count))
    for ($s = 1; $s -le $steps; $s++) {
        $c = New-Canvas
        Draw-Header $c.g $badge $title "Live Execution Evidence (Unedited Raw Log)" $rgb[0] $rgb[1] $rgb[2]
        Draw-Terminal $c.g 56 190 1168 452 $termTitle $termLines $s
        Draw-Footer $c.g $footerL $footerR
        $rep = if ($s -eq $steps) { 10 } else { 1 }
        & $saveFrame $c.bmp $rep
        $c.g.Dispose(); $c.bmp.Dispose()
    }
    # If the log exceeds 18 lines, automatically render a second full-tail page so PASS/RC=0 lines are never cut off!
    if ($termLines.Count -gt 18) {
        $tailLines = @($termLines | Select-Object -Skip 18 | Select-Object -First 18)
        if ($tailLines.Count -gt 0) {
            $c = New-Canvas
            Draw-Header $c.g $badge $title "Live Execution Evidence (Continued - Final Results)" $rgb[0] $rgb[1] $rgb[2]
            Draw-Terminal $c.g 56 190 1168 452 "$termTitle (page 2)" $tailLines $tailLines.Count
            Draw-Footer $c.g $footerL $footerR
            & $saveFrame $c.bmp 12
            $c.g.Dispose(); $c.bmp.Dispose()
        }
    }

    if ($null -ne $chart) {
        $c = New-Canvas
        Draw-Header $c.g $badge $title "Measured Quantitative Benchmark (Parsed From Raw Log)" $rgb[0] $rgb[1] $rgb[2]
        Draw-BarChart $c.g 56 205 1168 350 $chart.title $chart.labels $chart.vals $chart.max $chart.unit $rgb[0] $rgb[1] $rgb[2]
        if ($chart.note) {
            $fn = New-Object System.Drawing.Font("Segoe UI", 12, [System.Drawing.FontStyle]::Regular)
            $c.g.DrawString($chart.note, $fn, [System.Drawing.Brushes]::LightGray, 56, 582)
            $fn.Dispose()
        }
        Draw-Footer $c.g $footerL $footerR
        & $saveFrame $c.bmp 12
        $c.g.Dispose(); $c.bmp.Dispose()
    }

    if ($shotPath -and (Test-Path $shotPath)) {
        $c = New-Canvas
        Draw-Header $c.g $badge $title "Live Desktop Application UI / UX" $rgb[0] $rgb[1] $rgb[2]
        Draw-ImageFit $c.g $shotPath 56 184 1168 468 $shotCaption
        Draw-Footer $c.g $footerL $footerR
        & $saveFrame $c.bmp 14
        $c.g.Dispose(); $c.bmp.Dispose()
    }
    if ($null -ne $extraShots) {
        foreach ($es in $extraShots) {
            if ($null -ne $es -and $es.path -and (Test-Path $es.path)) {
                $c = New-Canvas
                Draw-Header $c.g $badge $title "Live Desktop Application UI / UX" $rgb[0] $rgb[1] $rgb[2]
                Draw-ImageFit $c.g $es.path 56 184 1168 468 $es.caption
                Draw-Footer $c.g $footerL $footerR
                & $saveFrame $c.bmp 12
                $c.g.Dispose(); $c.bmp.Dispose()
            }
        }
    }

    $outMp4 = Join-Path $outDir $fileName
    $prevEAP = $ErrorActionPreference; $ErrorActionPreference = "Continue"
    & ffmpeg -y -loglevel error -framerate 4 -i (Join-Path $vdir "f_%04d.png") `
        -c:v libx264 -r 24 -pix_fmt yuv420p -threads 1 -fflags +bitexact -flags:v +bitexact -map_metadata -1 `
        -movflags +faststart $outMp4
    $ffrc = $LASTEXITCODE
    $ErrorActionPreference = $prevEAP
    if ($ffrc -ne 0) { throw "ffmpeg failed for $fileName (rc=$ffrc)" }
    Write-Output "RENDERED: $fileName ($((Get-Item $outMp4).Length) B, $($script:frameIdx) keyframes)"
}

try {
    # Dynamically parse QNMF-v8 SPEEDUP_10X from raw_logs/02_qnmf_v8.txt (never hardcode stale numbers!)
    $qv8Raw = Get-Content (Join-Path $logDir "02_qnmf_v8.txt") -Encoding UTF8 -Raw
    $spMatches = [regex]::Matches($qv8Raw, 'SCALE_N=(\d+)[\s\S]*?SPEEDUP_10X=(\d+)')
    if ($spMatches.Count -lt 4) { throw "Could not parse 4 SCALE_N/SPEEDUP_10X entries from 02_qnmf_v8.txt" }
    $spLabels = @(); $spVals = @(); $spMax = 10.0
    foreach ($m in $spMatches) {
        $spLabels += ("N=" + $m.Groups[1].Value)
        $v = [double]$m.Groups[2].Value / 10.0
        $spVals += $v
        if ($v -gt $spMax) { $spMax = $v }
    }
    $spMax = [Math]::Ceiling($spMax / 5.0) * 5.0

    Render-Video "01_self_hosting_pure_ydv_compiler.mp4" "INNOVATION 01 / 10" "Pure-.ydv 3-Stage Self-Hosting Compiler" "Zero C, C++, Rust, or Python core runtime dependencies" @(56,189,248) `
        @("Most new languages rely on LLVM, GCC, C, or Rust indefinitely.", "External compiler stacks obscure trust and portability.") `
        @("Qadav compiles itself in pure .ydv (Stage0-independent).", "Stage1 == Stage2 == Stage3: 1,940,992 bytes SHA3-256 identical.", "Static Win64 PE import: KERNEL32.dll only.") `
        "raw_logs\01_bootstrap.txt" (@('$ .\bin\qadav_boot.exe') + (Load-CleanLines "01_bootstrap.txt" 14)) `
        (Join-Path $shotDir "ui_qadav_ide.png") "Real Capture: Qadav Desktop IDE v1.1 (Pure .ydv)"

    $l02Full = @('$ .\bin\qnmf_v8_eval.exe (selected summary + scaling gates)') +
        @(Get-Content (Join-Path $logDir "02_qnmf_v8.txt") -Encoding UTF8 | Where-Object { $_ -match 'FD_|AXIS5|CONTINUAL|SEED_LM|WINS|UNLEARN|QERA|SCALE_N|QV8_P|TF_P|SPEEDUP|ALL_GATES|MATCHED_PARAM' })
    Render-Video "02_qnmf_v8_transformer_free_ai.mp4" "INNOVATION 02 / 10" "QNMF-v8 Transformer-Free AI Core" "O(N) Gated Delta-Rule + SwiGLU + FWHT + Crystalline Slots" @(52,211,153) `
        @("Standard Attention scales O(N^2) in time and KV-cache memory.", "Many frameworks depend on external Python/PyTorch stacks.") `
        @("Scaling Bench (02_qnmf_v8.txt): QV8_P=3240 vs TF_P=3152.", "Full Alice 5-Seed Eval (separate): QV8=2938 == TF=2938.", "Alice: 2.240 vs 2.544 loss | 37.9% vs 29.9% byte accuracy.") `
        "raw_logs\02_qnmf_v8.txt" $l02Full `
        (Join-Path $shotDir "ui_neural_studio.png") "Real Capture: Qadav Neural Studio v3.0 (QNMF-v8)" `
        @{ title="Scaling Bench Speedup (QV8_P=3240 vs TF_P=3152 | 02_qnmf_v8.txt)"; labels=$spLabels; vals=$spVals; max=$spMax; unit="x faster"; note="Separate from Alice 5-seed matched-param eval (2938==2938). Intel i5-6200U CPU; 10% GPU cost is a research goal." } `
        $null "Do NOT mix scaling params (3240 vs 3152) with Alice eval params (2938==2938)."

    Render-Video "03_qnfw_v3_hmac_sha3_256_checkpoints.mp4" "INNOVATION 03 / 10" "QNFW v3 HMAC-SHA3-256 Checkpoints" "Standardized RFC 2104 MAC Authentication for All 15 Model Arrays" @(167,139,250) `
        @("Untrusted or tampered model weights corrupt live AI systems.", "Legacy 64-bit keys or partial hashes leave arrays unprotected.") `
        @("RFC 2104 HMAC-SHA3-256 (rate B=136), >=256-bit secret key.", "5/5 independent Python KAT vectors match bit-for-bit.", "Staged load-verify-then-commit; rejects 15/15 array flips + v2 downgrade.") `
        "raw_logs\03_qnfw_v3.txt" (@('$ tests\test_qnmf_v3_hmac.ydv') + (Load-CleanLines "03_qnfw_v3.txt" 16)) `
        "" "" $null $null "Key storage, OS swap, hibernation & crash dumps remain caller responsibilities."

    Render-Video "04_utf8_bpe_streaming_data_pipeline.mp4" "INNOVATION 04 / 10" "UTF-8 Streaming & Pure-.ydv BPE" "Strict RFC 3629 Hindi/Emoji Streaming + Lossless Subword Tokenizer" @(251,191,36) `
        @("Fixed ASCII token buffers silently truncate long & Unicode words.", "Splitting multi-byte Hindi or emoji across chunks corrupts text.") `
        @("Strict UTF-8 validation rejects overlong/surrogate/EOF errors (-6).", "11-byte chunk streaming keeps Hindi Devanagari & 4-byte emoji intact.", "Pure-.ydv QBPE v1 merges: 104B -> 73 tokens with lossless round-trip.") `
        "raw_logs\04_utf8_bpe.txt" (@('$ tests\test_utf8_bpe_pipeline.ydv') + (Load-CleanLines "04_utf8_bpe.txt" 16)) `
        "" "" $null $null "Byte-level Alice eval is separate from BPE subword tokenizer tests."

    Render-Video "05_vulkan_spirv_native_gpu_compute.mp4" "INNOVATION 05 / 10" "Pure-.ydv SPIR-V 1.5 & Vulkan GPU" "Direct Machine-Emitted GPU Compute Without CUDA or External Compilers" @(244,114,182) `
        @("Most AI ecosystems lock GPU compute behind CUDA & C++ toolchains.", "Incorrect buffer usage flags hide bugs without strict checks.") `
        @("317-word SPIR-V 1.5 float32 matmul emitted directly in pure .ydv.", "Fixed VK_BUFFER_USAGE_STORAGE_BUFFER_BIT=32 + full VkResult checks.", "Intel HD 520: 1x1x1..17x13x9 + QNMF W_Q 8x12x12 -> max_err_u6=0.") `
        "raw_logs\05_vulkan_matmul.txt + 05_vulkan_vec.txt" ((Load-CleanLines "05_vulkan_matmul.txt" 13) + @("--- Vector Parity ---") + (Load-CleanLines "05_vulkan_vec.txt" 4)) `
        "" "" $null $null "Scope: matmul & W_Q forward only. NO GPU backprop/training; val_layer=0 on host."

    Render-Video "06_qnmf_agent_unlearning_ecra.mp4" "INNOVATION 06 / 10" "Surgical Unlearning & ECRA Safety" "Fact Revocation, Abstention Decoding & Tamper-Evident Causal Traces" @(96,165,250) `
        @("Standard models struggle to erase a single fact without retraining.", "Unchecked reasoning traces can be silently altered or hallucinated.") `
        @("Revoked facts recall at 0% while preserved facts stay at 100%.", "OOD abstention gate reports 0% hallucination on test suite.", "QERA causal trace catches tampering deterministically.") `
        "raw_logs\06_qnmf_agent_unlearning_ecra.txt" (Load-CleanLines "06_qnmf_agent_unlearning_ecra.txt" 17) `
        (Join-Path $shotDir "ui_neural_studio.png") "Real Capture: Qadav Neural Studio v3.0" `
        $null $null "Measured on structured synthetic suites (not open-web hallucination proof)."

    Render-Video "07_25_defensive_algorithms_suite.mp4" "INNOVATION 07 / 10" "25 Technical Algorithms Suite" "Pure-.ydv Implementations Verified Live (QEMWV, AAD, BARAT, SEA...)" @(45,212,191) `
        @("AI safety, integrity, and attestation often live in separate tools.", "Prototypes frequently rely on stubs or shared dummy wrappers.") `
        @("25 pure-.ydv technical algorithm checks pass live (PATENTS_25_FULL_PASS).", "Includes QEMWV, AAD, BARAT, SEA, EEA, QESI, MCTP, TTPCR, QERA, PCC.", "Executed directly inside Qadav's own compiled native binary.") `
        "raw_logs\07_patents_25.txt" (@('$ .\bin\test_25_patents_full.exe') + (Load-CleanLines "07_patents_25.txt" 16)) `
        "" "" $null $null "Legal patent filing/grant status is outside repository scope."

    Render-Video "08_memory_safety_raii_concurrency.mp4" "INNOVATION 08 / 10" "Memory Safety & Native Concurrency" "Borrow/Move/UAF/Double-Free/Send-Sync Checks + 4-Thread Atomics" @(251,146,60) `
        @("Manual memory bugs cause crashes and security vulnerabilities.", "Data races silently corrupt concurrent servers and AI pipelines.") `
        @("11 negative compile-time safety gates catch errors before code runs.", "Runtime OOB / --mem-debug traps catch invalid memory access (rc=99).", "Send/Sync checker (code=25) + 4-thread 400k atomic stress pass.") `
        "raw_logs\08_memory_safety_concurrency.txt" (Load-CleanLines "08_memory_safety_concurrency.txt" 17) `
        "" "" $null $null "Full alias analysis & advanced optimizer gaps remain tracked in ECO-01/M124.7."

    $l09Full = (Load-CleanLines "09_gui_capture_log.txt" 6) + @("--- ECO-04 Unicode File Viewer Tests ---") + (Load-CleanLines "09_file_viewer_unicode_test.txt" 28)
    Render-Video "09_native_win32_gui_and_ide.mp4" "INNOVATION 09 / 10" "Native Win32 GUI Framework & IDE" "Zero-Electron Desktop Software | Native UTF-16 & GetMessageW" @(129,140,248) `
        @("Electron/WebView desktop tools ship massive runtimes & RAM overhead.", "Polling loops (PeekMessageA+Sleep) cause visible UI lag.") `
        @("File Viewer upgraded: CreateDialogIndirectParamW + GetMessageW.", "CreateFileW + SetWindowTextW: Hindi & Emoji surrogate pairs verified.", "All 3 screenshots captured live via EnumWindows + PrintWindow(2).") `
        "raw_logs\09_gui_capture_log.txt + 09_file_viewer_unicode_test.txt" $l09Full `
        (Join-Path $shotDir "ui_qadav_ide.png") "Real Capture 1/3: Qadav Desktop IDE v1.1 (936x519)" $null `
        @(
            @{ path=(Join-Path $shotDir "ui_neural_studio.png"); caption="Real Capture 2/3: Qadav Neural Studio v3.0 (816x559)" },
            @{ path=(Join-Path $shotDir "ui_file_viewer.png"); caption="Real Capture 3/3: Qadav File Viewer (736x479, is_unicode=True, GetMessageW)" }
        ) "IDE/Neural Studio still use PeekMessageA+Sleep; nested flex/grid open (ECO-02/03)."

    Render-Video "10_cross_platform_tls_toolchain_ecosystem.mp4" "INNOVATION 10 / 10" "Native Toolchain, TLS & Ecosystem" "61 Stdlib Modules, qpk, LSP, Debugger, Schannel TLS & Cross-Binaries" @(56,189,248) `
        @("Languages fail adoption without CLI, LSP, debugger, TLS & packages.", "Many ecosystems pull external C OpenSSL or Node/Python tooling.") `
        @("Complete native CLI/LSP/Debugger/Build/Package toolchain in pure .ydv.", "Live Win32 Schannel TLS loopback verified (TCP_TLS_EXIT=0).", "61 stdlib modules, 6 compiler, 11 tools, 12 example dirs, 68 tests.") `
        "raw_logs\10_toolchain_tls_log.txt" (Load-CleanLines "10_toolchain_tls_log.txt" 17) `
        (Join-Path $shotDir "ui_qadav_ide.png") "Real Capture: Integrated Qadav Desktop Workspace" `
        $null $null "WS handshake, H2 HPACK, full SQL engine & macOS SIP debug remain open (ECO-06..10)."

    # Generate SHA-256 manifest for videos, screenshots, and raw logs
    $manifestPath = Join-Path $MediaRoot "MEDIA_SHA256_MANIFEST.txt"
    $mItems = @()
    $mItems += Get-ChildItem $outDir -Filter "*.mp4" | Sort-Object Name
    $mItems += Get-ChildItem $shotDir -Filter "*.png" | Sort-Object Name
    $mItems += Get-ChildItem $logDir -Filter "*.txt" | Sort-Object Name
    $lines = @("# QADAV 3.0.0 Launch Media SHA-256 Manifest", "# Generated: $((Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ'))")
    foreach ($it in $mItems) {
        $rel = $it.FullName.Substring((Resolve-Path $MediaRoot).Path.Length + 1).Replace('\','/')
        $hash = (Get-FileHash -Path $it.FullName -Algorithm SHA256).Hash
        $lines += "$hash  $($it.Length)  $rel"
    }
    $lines | Out-File -FilePath $manifestPath -Encoding UTF8
    Write-Output "MANIFEST_WRITTEN: $manifestPath ($($mItems.Count) entries)"
}
finally {
    if (Test-Path $tmpRoot) { Remove-Item -Recurse -Force $tmpRoot -ErrorAction SilentlyContinue }
}
