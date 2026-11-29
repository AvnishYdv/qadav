# scripts/test_compiler_modules.ps1
# Tests in-compiler multi-module discovery, dependency resolution, and native compilation.
$ErrorActionPreference = "Stop"
$rootDir = Resolve-Path (Join-Path $PSScriptRoot "..")
$tmp = Join-Path $rootDir "TMP\test_modules_work"

try {
    if (-not (Test-Path $tmp)) { New-Item -ItemType Directory -Path $tmp -Force | Out-Null }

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

    [System.IO.File]::WriteAllText((Join-Path $tmp "MathOps.ydv"), $modMath, [System.Text.Encoding]::UTF8)
    [System.IO.File]::WriteAllText((Join-Path $tmp "AppRunner.ydv"), $modApp, [System.Text.Encoding]::UTF8)

    $compiler = Join-Path $rootDir "compiler\qyn_native.ps1"
    $appYdv = Join-Path $tmp "AppRunner.ydv"
    $appExe = Join-Path $tmp "AppRunner.exe"

    & powershell -ExecutionPolicy Bypass -File $compiler compile $appYdv -o $appExe
    $p = Start-Process -FilePath $appExe -PassThru -Wait
    $code = $p.ExitCode

    Write-Host ("Module Compilation Test Result: ExitCode = " + $code)
    if ($code -eq 42) {
        Write-Host "[PASS] In-Compiler Multi-Module Resolution & Native Linking VERIFIED!" -ForegroundColor Green
    } else {
        throw "Failed: Expected ExitCode 42, got $code"
    }
} finally {
    if (Test-Path $tmp) {
        Remove-Item -Path $tmp -Recurse -Force -ErrorAction SilentlyContinue
    }
}
