using module ..\compiler\qadav_module_resolver.psm1

# scripts/test_module_resolver_hardening.ps1
# Qadav Module System: Comprehensive Hardening & Diagnostic Verification Suite
#
# Tests Verified:
# 1. Normal Multi-Module Compilation & Execution (linking MathOps -> AppRunner, exit 42)
# 2. Cyclic Dependency Diagnostics (Cycle A <-> B trapped cleanly)
# 3. Duplicate Module Name Detection trapped cleanly
# 4. Duplicate Export Symbol Detection trapped cleanly
# 5. Private/Public Symbol Visibility Enforcement trapped cleanly
# 6. Import Alias Collision Detection trapped cleanly
# 7. Unresolved / Missing Module Dependency Diagnostics trapped cleanly
# 8. Clean try/finally test hygiene

param(
    [switch]$KeepArtifacts = $false
)

$ErrorActionPreference = "Stop"
$rootDir = Resolve-Path (Join-Path $PSScriptRoot "..")
$workDir = Join-Path $rootDir "TMP\module_hardening_workspace"

Write-Host "================================================================================" -ForegroundColor Cyan
Write-Host "      QADAV MODULE SYSTEM: COMPREHENSIVE HARDENING & DIAGNOSTIC SUITE          " -ForegroundColor Cyan
Write-Host "================================================================================" -ForegroundColor Cyan

try {
    if (-not (Test-Path $workDir)) {
        New-Item -ItemType Directory -Path $workDir -Force | Out-Null
    }



    # -------------------------------------------------------------------------
    # PART 1: Normal Multi-Module Compilation & Execution
    # -------------------------------------------------------------------------
    Write-Host "`n[1/7] Testing Normal Multi-Module Compilation & Execution..." -ForegroundColor Yellow
    $modMath = @"
module MathOps ·

export process compute_sum⸨int64 a ⸴ int64 b⸩ → int64 ⟦
    int64 s ↦ a ⊕ b ·
    yield s ·
⟧
"@

    $modApp = @"
module AppRunner ·

import MathOps as M ·

process main⸨⸩ → int64 ⟦
    int64 x ↦ 25 ·
    int64 y ↦ 17 ·
    int64 total ↦ M::compute_sum⸨x ⸴ y⸩ ·
    yield total ·
⟧
"@
    $mathFile = Join-Path $workDir "MathOps.ydv"
    $appFile = Join-Path $workDir "AppRunner.ydv"
    $appExe = Join-Path $workDir "AppRunner.exe"
    [System.IO.File]::WriteAllText($mathFile, $modMath, [System.Text.Encoding]::UTF8)
    [System.IO.File]::WriteAllText($appFile, $modApp, [System.Text.Encoding]::UTF8)

    $compiler = Join-Path $rootDir "compiler\qyn_native.ps1"
    & powershell -ExecutionPolicy Bypass -File $compiler compile $appFile -o $appExe
    $p = Start-Process -FilePath $appExe -PassThru -Wait
    if ($p.ExitCode -ne 42) {
        throw "Normal module execution failed! Expected 42, got $($p.ExitCode)"
    }
    Write-Host "  [PASS] Multi-Module Linking and Execution Verified (Exit: 42)" -ForegroundColor Green

    # -------------------------------------------------------------------------
    # PART 2: Cyclic Dependency Detection
    # -------------------------------------------------------------------------
    Write-Host "`n[2/7] Testing Cyclic Dependency Diagnostics..." -ForegroundColor Yellow
    $modCycleA = @"
module CycleA ·
import CycleB ·
export process get_a⸨⸩ → int64 ⟦ yield 1 · ⟧
"@
    $modCycleB = @"
module CycleB ·
import CycleA ·
export process get_b⸨⸩ → int64 ⟦ yield 2 · ⟧
"@
    $cycleAFile = Join-Path $workDir "CycleA.ydv"
    $cycleBFile = Join-Path $workDir "CycleB.ydv"
    [System.IO.File]::WriteAllText($cycleAFile, $modCycleA, [System.Text.Encoding]::UTF8)
    [System.IO.File]::WriteAllText($cycleBFile, $modCycleB, [System.Text.Encoding]::UTF8)

    $res = [QadavModuleResolver]::new()
    $res.AddModule($cycleAFile)
    $res.AddModule($cycleBFile)
    $cycleTrapped = $false
    try {
        $res.BundleCompilationUnit("CycleA")
    } catch {
        if ($_.Exception.Message -match "Circular module dependency detected") {
            $cycleTrapped = $true
            Write-Host "  [PASS] Circular Dependency Trapped: $($_.Exception.Message)" -ForegroundColor Green
        }
    }
    if (-not $cycleTrapped) { throw "Cyclic dependency was NOT trapped!" }

    # -------------------------------------------------------------------------
    # PART 3: Duplicate Module Name Detection
    # -------------------------------------------------------------------------
    Write-Host "`n[3/7] Testing Duplicate Module Name Diagnostics..." -ForegroundColor Yellow
    $dupModTrapped = $false
    try {
        $resDup = [QadavModuleResolver]::new()
        $resDup.AddModule($mathFile)
        $resDup.AddModule($mathFile) # adding same module twice
    } catch {
        if ($_.Exception.Message -match "Duplicate module name") {
            $dupModTrapped = $true
            Write-Host "  [PASS] Duplicate Module Name Trapped: $($_.Exception.Message)" -ForegroundColor Green
        }
    }
    if (-not $dupModTrapped) { throw "Duplicate module name was NOT trapped!" }

    # -------------------------------------------------------------------------
    # PART 4: Duplicate Export Symbol Detection
    # -------------------------------------------------------------------------
    Write-Host "`n[4/7] Testing Duplicate Export Symbol Diagnostics..." -ForegroundColor Yellow
    $modDupExport = @"
module DupExportMod ·
export process foo⸨⸩ → int64 ⟦ yield 1 · ⟧
export process foo⸨⸩ → int64 ⟦ yield 2 · ⟧
"@
    $dupExportFile = Join-Path $workDir "DupExportMod.ydv"
    [System.IO.File]::WriteAllText($dupExportFile, $modDupExport, [System.Text.Encoding]::UTF8)
    $dupExportTrapped = $false
    try {
        $resExp = [QadavModuleResolver]::new()
        $resExp.AddModule($dupExportFile)
    } catch {
        if ($_.Exception.Message -match "Duplicate export symbol") {
            $dupExportTrapped = $true
            Write-Host "  [PASS] Duplicate Export Symbol Trapped: $($_.Exception.Message)" -ForegroundColor Green
        }
    }
    if (-not $dupExportTrapped) { throw "Duplicate export symbol was NOT trapped!" }

    # -------------------------------------------------------------------------
    # PART 5: Private/Public Symbol Visibility Enforcement
    # -------------------------------------------------------------------------
    Write-Host "`n[5/7] Testing Private/Public Symbol Visibility Enforcement..." -ForegroundColor Yellow
    $modPrivate = @"
module PrivateLib ·
process secret_internal⸨⸩ → int64 ⟦ yield 99 · ⟧
"@
    $modCaller = @"
module PrivCaller ·
import PrivateLib as P ·
process main⸨⸩ → int64 ⟦
    int64 s ↦ P::secret_internal⸨⸩ ·
    yield s ·
⟧
"@
    $privLibFile = Join-Path $workDir "PrivateLib.ydv"
    $privCallerFile = Join-Path $workDir "PrivCaller.ydv"
    [System.IO.File]::WriteAllText($privLibFile, $modPrivate, [System.Text.Encoding]::UTF8)
    [System.IO.File]::WriteAllText($privCallerFile, $modCaller, [System.Text.Encoding]::UTF8)

    $resVis = [QadavModuleResolver]::new()
    $resVis.AddModule($privLibFile)
    $resVis.AddModule($privCallerFile)
    $visTrapped = $false
    try {
        $resVis.BundleCompilationUnit("PrivCaller")
    } catch {
        if ($_.Exception.Message -match "Visibility violation: Symbol 'secret_internal' in module 'PrivateLib' is private") {
            $visTrapped = $true
            Write-Host "  [PASS] Private Visibility Violation Trapped: $($_.Exception.Message)" -ForegroundColor Green
        }
    }
    if (-not $visTrapped) { throw "Private symbol visibility violation was NOT trapped!" }

    # -------------------------------------------------------------------------
    # PART 6: Import Alias Collision Detection
    # -------------------------------------------------------------------------
    Write-Host "`n[6/7] Testing Import Alias Collision Diagnostics..." -ForegroundColor Yellow
    $modAliasCollision = @"
module AliasCollision ·
import MathOps as X ·
import PrivateLib as X ·
process main⸨⸩ → int64 ⟦ yield 0 · ⟧
"@
    $aliasColFile = Join-Path $workDir "AliasCollision.ydv"
    [System.IO.File]::WriteAllText($aliasColFile, $modAliasCollision, [System.Text.Encoding]::UTF8)
    $aliasTrapped = $false
    try {
        $resAlias = [QadavModuleResolver]::new()
        $resAlias.AddModule($aliasColFile)
    } catch {
        if ($_.Exception.Message -match "Import alias collision") {
            $aliasTrapped = $true
            Write-Host "  [PASS] Import Alias Collision Trapped: $($_.Exception.Message)" -ForegroundColor Green
        }
    }
    if (-not $aliasTrapped) { throw "Import alias collision was NOT trapped!" }

    # -------------------------------------------------------------------------
    # PART 7: Unresolved / Missing Module Dependency Diagnostics
    # -------------------------------------------------------------------------
    Write-Host "`n[7/7] Testing Unresolved Module Diagnostics..." -ForegroundColor Yellow
    $modMissing = @"
module MissingCaller ·
import NonExistentModule as N ·
process main⸨⸩ → int64 ⟦ yield 0 · ⟧
"@
    $missingFile = Join-Path $workDir "MissingCaller.ydv"
    [System.IO.File]::WriteAllText($missingFile, $modMissing, [System.Text.Encoding]::UTF8)
    $missingTrapped = $false
    try {
        $resMiss = [QadavModuleResolver]::new()
        $resMiss.AddModule($missingFile)
        $resMiss.BundleCompilationUnit("MissingCaller")
    } catch {
        if ($_.Exception.Message -match "Unresolved module dependency 'NonExistentModule'") {
            $missingTrapped = $true
            Write-Host "  [PASS] Unresolved Module Dependency Trapped: $($_.Exception.Message)" -ForegroundColor Green
        }
    }
    if (-not $missingTrapped) { throw "Unresolved module dependency was NOT trapped!" }

    Write-Host "`n>>> QADAV MODULE SYSTEM HARDENING & DIAGNOSTICS: PASSED (Exit 0) <<<" -ForegroundColor Green
    exit 0

} catch {
    Write-Host "`nERROR during module hardening test: $_" -ForegroundColor Red
    Write-Host $_.ScriptStackTrace -ForegroundColor DarkRed
    exit 1
} finally {
    if (-not $KeepArtifacts -and (Test-Path $workDir)) {
        Remove-Item -Path $workDir -Recurse -Force -ErrorAction SilentlyContinue
    }
}
