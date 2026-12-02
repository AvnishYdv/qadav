# scripts/bootstrap.ps1
# Reproducible 3-Stage Self-Hosting Bootstrap for Qadav (.ydv)
# Stage 0 (verified seed) -> Stage 1 -> Stage 2 -> Stage 3 -> bin/qyn_native.exe

param(
    [string]$SeedPath     = "",
    [string]$ManifestPath = "",
    [string]$SourcePath   = "",
    [string]$OutBinPath   = "",
    [string]$WorkDir      = "",
    [switch]$SkipInstall,
    [switch]$KeepWorkDir
)

$ErrorActionPreference = "Stop"
$rootDir = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path

if (-not $SeedPath)     { $SeedPath     = Join-Path $rootDir "bootstrap\stage0\qyn_stage0_seed.exe" }
if (-not $ManifestPath) { $ManifestPath = Join-Path $rootDir "bootstrap\stage0\SEED_SHA256.txt" }
if (-not $SourcePath)   { $SourcePath   = Join-Path $rootDir "compiler\qyn_native.ydv" }
if (-not $OutBinPath)   { $OutBinPath   = Join-Path $rootDir "bin\qyn_native.exe" }
if (-not $WorkDir)      { $WorkDir      = Join-Path $rootDir "tmp_bootstrap" }

Write-Host "=== Qadav Reproducible 3-Stage Self-Hosting Bootstrap ==="
Write-Host "Source   : $SourcePath"
Write-Host "Stage 0  : $SeedPath"
Write-Host "Manifest : $ManifestPath"

# 1. Verify Stage 0 seed existence and manifest integrity
if (-not (Test-Path $SeedPath)) {
    Write-Error "BOOTSTRAP_ERROR(11): Missing Stage 0 seed binary at '$SeedPath'"
    exit 11
}
if (-not (Test-Path $ManifestPath)) {
    Write-Error "BOOTSTRAP_ERROR(12): Missing Stage 0 manifest at '$ManifestPath'"
    exit 12
}
if (-not (Test-Path $SourcePath)) {
    Write-Error "BOOTSTRAP_ERROR(15): Missing compiler source at '$SourcePath'"
    exit 15
}

$expectedSha  = $null
$expectedSize = $null
foreach ($line in Get-Content $ManifestPath) {
    if ($line -match '^SHA256=([A-Fa-f0-9]{64})$') { $expectedSha = $Matches[1].ToUpperInvariant() }
    if ($line -match '^SIZE=(\d+)$') { $expectedSize = [int64]$Matches[1] }
}
if (-not $expectedSha -or -not $expectedSize) {
    Write-Error "BOOTSTRAP_ERROR(12): Invalid Stage 0 manifest format in '$ManifestPath'"
    exit 12
}

$seedInfo = Get-Item $SeedPath
$actualSha = (Get-FileHash $SeedPath -Algorithm SHA256).Hash.ToUpperInvariant()
$magic = [System.IO.File]::ReadAllBytes($SeedPath)
if ($magic.Length -lt 64 -or $magic[0] -ne 0x4D -or $magic[1] -ne 0x5A) {
    Write-Error "BOOTSTRAP_ERROR(13): Stage 0 seed is not a valid MZ/PE executable"
    exit 13
}
if ($seedInfo.Length -ne $expectedSize -or $actualSha -ne $expectedSha) {
    Write-Error "BOOTSTRAP_ERROR(13): Stage 0 integrity check failed! Expected SHA256=$expectedSha SIZE=$expectedSize, Got SHA256=$actualSha SIZE=$($seedInfo.Length)"
    exit 13
}
Write-Host "[OK] Stage 0 verified: SHA256=$actualSha ($($seedInfo.Length) bytes)"

# 2. Prepare clean staging directory (removes any stale partial artifacts)
if (Test-Path $WorkDir) { Remove-Item -Recurse -Force $WorkDir }
New-Item -ItemType Directory -Path $WorkDir -Force | Out-Null

try {
    $s1 = Join-Path $WorkDir "stage1.exe"
    $s2 = Join-Path $WorkDir "stage2.exe"
    $s3 = Join-Path $WorkDir "stage3.exe"

    $stages = @(
        @{ Name = "Stage 1"; Compiler = $SeedPath; Out = $s1 },
        @{ Name = "Stage 2"; Compiler = $s1;       Out = $s2 },
        @{ Name = "Stage 3"; Compiler = $s2;       Out = $s3 }
    )

    $hashes = @{}
    foreach ($st in $stages) {
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        & $st.Compiler $SourcePath -o $st.Out
        $rc = $LASTEXITCODE
        $sw.Stop()
        if ($rc -ne 0 -or -not (Test-Path $st.Out)) {
            Write-Error "BOOTSTRAP_ERROR(14): $($st.Name) compilation failed (rc=$rc)"
            exit 14
        }
        $sz = (Get-Item $st.Out).Length
        if ($sz -lt 512) {
            Write-Error "BOOTSTRAP_ERROR(14): $($st.Name) produced truncated output ($sz bytes)"
            exit 14
        }
        $h = (Get-FileHash $st.Out -Algorithm SHA256).Hash.ToUpperInvariant()
        $hashes[$st.Name] = $h
        Write-Host ("{0}: SHA256={1} SIZE={2} TIME={3}ms" -f $st.Name, $h, $sz, [math]::Round($sw.Elapsed.TotalMilliseconds, 2))
    }

    $h1 = $hashes["Stage 1"]
    $h2 = $hashes["Stage 2"]
    $h3 = $hashes["Stage 3"]
    $match23  = ($h2 -eq $h3)
    $match123 = ($h1 -eq $h2 -and $h2 -eq $h3)
    Write-Host "Fixed-Point Check: Stage2==Stage3=$match23 | Stage1==Stage2==Stage3=$match123"

    if (-not $match123) {
        Write-Error "BOOTSTRAP_ERROR(14): Non-deterministic bootstrap! Stage1=$h1 Stage2=$h2 Stage3=$h3"
        exit 14
    }

    if (-not $SkipInstall) {
        $outDir = Split-Path -Parent $OutBinPath
        if ($outDir -and -not (Test-Path $outDir)) { New-Item -ItemType Directory -Path $outDir -Force | Out-Null }
        $tmpDest = "$OutBinPath.tmp"
        Copy-Item $s3 $tmpDest -Force
        Move-Item $tmpDest $OutBinPath -Force
        $installedSha = (Get-FileHash $OutBinPath -Algorithm SHA256).Hash.ToUpperInvariant()
        if ($installedSha -ne $h3) {
            Write-Error "BOOTSTRAP_ERROR(14): Installed binary hash mismatch ($installedSha != $h3)"
            exit 14
        }
        Write-Host "[OK] Installed verified compiler: $OutBinPath (SHA256=$installedSha)"
    }
}
finally {
    if (-not $KeepWorkDir -and (Test-Path $WorkDir)) {
        Remove-Item -Recurse -Force $WorkDir -ErrorAction SilentlyContinue
    }
}

exit 0
