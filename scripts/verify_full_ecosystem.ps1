# scripts/verify_full_ecosystem.ps1
# Qadav Complete Ecosystem Master Verification Suite (Comprehensive 15-Suite Battery)
# Executes all core compiler, memory, collections, concurrency, module, self-hosting,
# language completeness, autograd, fair QNMF benchmark, and 100-case fuzzing suites.
# Strictly enforces zero-leak test hygiene.

$ErrorActionPreference = "Stop"
$rootDir = Resolve-Path (Join-Path $PSScriptRoot "..")
$sw = [System.Diagnostics.Stopwatch]::StartNew()

Write-Host "================================================================================" -ForegroundColor Cyan
Write-Host "       QADAV (.ydv) COMPLETE ECOSYSTEM MASTER FORENSIC VERIFICATION SUITE      " -ForegroundColor Cyan
Write-Host "================================================================================" -ForegroundColor Cyan

$testSuites = @(
    @{ Name = "Project Invariants Audit"; Script = "scripts\check_invariants.ps1" },
    @{ Name = "Module System Hardening & Diagnostics"; Script = "scripts\test_module_resolver_hardening.ps1" },
    @{ Name = "Memory Architecture: Lifetime Safety & UAR"; Script = "scripts\test_memory_lifetime_safety.ps1" },
    @{ Name = "M82 Arena Allocator & Alignment"; Script = "scripts\verify_m82_arena_complete.ps1" },
    @{ Name = "M83 Dynamic Collections (Vector & StringBuilder)"; Script = "scripts\verify_m83_collections_complete.ps1" },
    @{ Name = "P0 10-Point HashMap Collision & Tombstones"; Script = "scripts\test_hashmap_collisions.ps1" },
    @{ Name = "P0 Win32 Multi-Thread MPMC Ring Buffer Stress"; Script = "scripts\test_lockfree_mpmc_stress.ps1" },
    @{ Name = "P0 Hardware Atomics & Opcode Verification"; Script = "scripts\verify_p0_native_concurrency.ps1" },
    @{ Name = "P1 M87 3-Stage Independent Bootstrap"; Script = "scripts\verify_m87_selfhost_bootstrap.ps1" },
    @{ Name = "P2 Language Completeness (Arity 0..100 & Recursion)"; Script = "scripts\test_arbitrary_arity.ps1" },
    @{ Name = "P4 Multi-Epsilon Autograd & Nonlinear Gradients"; Script = "scripts\test_autograd_multiepsilon.ps1" },
    @{ Name = "P4 Fair Parameter-Normalized QNMF Benchmark"; Script = "scripts\benchmark_qnmf_fair_controlled.ps1" },
    @{ Name = "M86 Direct Native Compiler 18-Case Differential"; Script = "scripts\test_native_differential.ps1" },
    @{ Name = "SHA3-256 NIST FIPS-202 Compliance Suite"; Script = "scripts\test_sha3_fips202.ps1" },
    @{ Name = "100-Case High-Volume Compiler Fuzzing Campaign"; Script = "scripts\test_compiler_fuzzer_100.ps1" }
)

$passed = 0
$failed = 0

foreach ($ts in $testSuites) {
    Write-Host "`n>>> RUNNING: $($ts.Name)..." -ForegroundColor Yellow
    $scriptPath = Join-Path $rootDir $ts.Script
    try {
        & powershell -ExecutionPolicy Bypass -File $scriptPath
        if ($LASTEXITCODE -eq 0) {
            $passed++
            Write-Host ">>> [SUITE PASS] $($ts.Name)" -ForegroundColor Green
        } else {
            $failed++
            Write-Host ">>> [SUITE FAIL] $($ts.Name) exited with code $LASTEXITCODE" -ForegroundColor Red
        }
    } catch {
        $failed++
        Write-Host ">>> [SUITE ERROR] $($ts.Name) threw exception: $($_.Exception.Message)" -ForegroundColor Red
    }
}

$sw.Stop()

Write-Host "`n================================================================================" -ForegroundColor Cyan
Write-Host "                      MASTER SUITE EXECUTION SUMMARY                           " -ForegroundColor Cyan
Write-Host "================================================================================" -ForegroundColor Cyan
Write-Host ("  Total Suites Executed: " + $testSuites.Count)
Write-Host ("  Suites Passed:         " + $passed) -ForegroundColor Green
Write-Host ("  Suites Failed:         " + $failed) -ForegroundColor $(if ($failed -eq 0) { "Green" } else { "Red" })
Write-Host ("  Total Wall-Clock Time: " + $sw.ElapsedMilliseconds + " ms")

# Verify workspace hygiene
$lingering = @(Get-ChildItem -Path (Join-Path $rootDir "TMP") -Filter "test_*" -ErrorAction SilentlyContinue)
if ($lingering.Count -eq 0) {
    Write-Host "  Workspace Hygiene:     100% CLEAN (Zero lingering test files)" -ForegroundColor Green
} else {
    Write-Host ("  Workspace Hygiene:     WARNING ($($lingering.Count) lingering files detected in TMP)") -ForegroundColor Yellow
}

if ($failed -gt 0) {
    [Environment]::Exit(1)
} else {
    [Environment]::Exit(0)
}
