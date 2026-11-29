# scripts/test_m88_p3_bitwise.ps1
# M88-P3-F Verification Suite: 64-bit Bitwise, Shift, Unary NOT/NEG, Relational (<=, >=), Logical (&&/∧, ||/∨)

$ErrorActionPreference = "Stop"
$rootDir = Resolve-Path (Join-Path $PSScriptRoot "..")
$tmpDir = Join-Path $rootDir "TMP\m88_p3_bitwise"
$origLoc = Get-Location

try {
    if (Test-Path $tmpDir) { Remove-Item -Recurse -Force $tmpDir }
    New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null

    Write-Host "================================================================================" -ForegroundColor Cyan
    Write-Host "  M88-P3-F: BITWISE, SHIFT, RELATIONAL & LOGICAL OPS VERIFICATION" -ForegroundColor Cyan
    Write-Host "================================================================================" -ForegroundColor Cyan

    $llPath = Join-Path $tmpDir "qn.ll"
    $objPath = Join-Path $tmpDir "qn.o"
    $s1Exe = Join-Path $tmpDir "qyn_stage1.exe"
    $compilerExe = Join-Path $tmpDir "qyn_native_e2e.exe"

    & (Join-Path $rootDir "bin\qyn.exe") emit-llvm (Join-Path $rootDir "compiler\qyn_stage1_boot.ydv") | Out-File -FilePath $llPath -Encoding ascii
    $lines = Get-Content $llPath
    $seen = @{}
    $filtered = @()
    $decls = @(
        "declare i64 @pe_get_byte(i64, i64)",
        "declare void @pe_set_byte(i64, i64, i64)",
        "declare void @pe_set_u16(i64, i64, i64)",
        "declare void @pe_set_u32(i64, i64, i64)",
        "declare void @pe_set_u64(i64, i64, i64)",
        "declare i64 @qadav_file_open_read(i64)",
        "declare i64 @qadav_file_open_write(i64)",
        "declare i64 @qadav_file_read(i64, i64, i64)",
        "declare i64 @qadav_file_write(i64, i64, i64)",
        "declare i64 @qadav_file_close(i64)",
        "declare i64 @GetCommandLineA()",
        "declare i64 @GetStdHandle(i64)",
        "declare i64 @ReadFile(i64, i64, i64, i64, i64)",
        "declare i64 @WriteFile(i64, i64, i64, i64, i64)",
        "declare i64 @CloseHandle(i64)",
        "declare i64 @VirtualAlloc(i64, i64, i64, i64)"
    )
    foreach ($l in $lines) {
        $t = $l.Trim()
        if ($t -match '^declare\s+') {
            if (-not $seen.ContainsKey($t)) { $seen[$t] = $true; $filtered += $l }
        } else {
            $filtered += $l
            if ($t -match '^source_filename') { $filtered += $decls }
        }
    }
    Set-Content -Path $llPath -Value $filtered -Encoding ascii
    & clang -c -O2 $llPath -o $objPath -Wno-override-module
    if ($LASTEXITCODE -ne 0) { throw "clang failed" }

    $rtObjs = @(
        (Join-Path $rootDir "TMP\runtime_objs\io.o"),
        (Join-Path $rootDir "TMP\runtime_objs\rt.o"),
        (Join-Path $rootDir "TMP\runtime_objs\pe.o"),
        (Join-Path $rootDir "TMP\runtime_objs\alloc.o")
    ) -join " "
    $kernelLib = Join-Path $rootDir "TMP\runtime_objs\kernel32.lib"
    cmd.exe /c "clang -O2 `"$objPath`" $rtObjs -nostdlib -fuse-ld=lld -Wl,-entry:main -Wl,-subsystem:console `"$kernelLib`" -o `"$s1Exe`""
    if (-not (Test-Path $s1Exe)) { throw "Failed to link Stage 1" }
    cmd.exe /c "`"$s1Exe`" --stdin < `"$(Join-Path $rootDir 'compiler\qyn_native.ydv')`" > `"$compilerExe`""
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $compilerExe)) { throw "Failed to compile qyn_native.ydv" }

    Set-Location $tmpDir
    $passed = 0
    $failed = 0

    function Test-BitOp([string]$name, [string]$src, [int]$expectedExit) {
        $inFile = Join-Path $tmpDir "qyn_input.ydv"
        $outFile = Join-Path $tmpDir "out_$name.exe"
        if (Test-Path $outFile) { Remove-Item $outFile -Force }
        [System.IO.File]::WriteAllText($inFile, $src, [System.Text.UTF8Encoding]::new($false))
        cmd.exe /c "`"$compilerExe`" --stdin < `"$inFile`" > `"$outFile`""
        if ($LASTEXITCODE -ne 0 -or -not (Test-Path $outFile)) {
            Write-Host "  [FAIL] $name (Compile failed rc=$LASTEXITCODE)" -ForegroundColor Red
            $script:failed++
            return
        }
        & $outFile
        $rc = $LASTEXITCODE
        if ($rc -eq $expectedExit) {
            Write-Host "  [PASS] $name -> exit=$rc (expected=$expectedExit)" -ForegroundColor Green
            $script:passed++
        } else {
            Write-Host "  [FAIL] $name -> exit=$rc (expected=$expectedExit)" -ForegroundColor Red
            $script:failed++
        }
    }

    Test-BitOp "Bitwise_AND"     "process main() { yield 255 & 15 . }" 15
    Test-BitOp "Bitwise_OR"      "process main() { yield 240 | 15 . }" 255
    Test-BitOp "Bitwise_XOR"     "process main() { yield 255 ^ 240 . }" 15
    Test-BitOp "Bitwise_NOT"     "process main() { yield (~0) & 255 . }" 255
    Test-BitOp "Unary_Neg"       "process main() { yield 50 + (-8) . }" 42
    Test-BitOp "Shift_Left"      "process main() { yield 1 << 4 . }" 16
    Test-BitOp "Shift_Right"     "process main() { yield 256 >> 3 . }" 32
    Test-BitOp "Logical_AND_T"   "process main() { yield 5 && 9 . }" 1
    Test-BitOp "Logical_AND_F"   "process main() { yield 1 && 0 . }" 0
    Test-BitOp "Logical_OR_T"    "process main() { yield 0 || 7 . }" 1
    Test-BitOp "Logical_OR_F"    "process main() { yield 0 || 0 . }" 0
    Test-BitOp "Relational_LE_T" "process main() { yield 3 <= 3 . }" 1
    Test-BitOp "Relational_LE_F" "process main() { yield 4 <= 3 . }" 0
    Test-BitOp "Relational_GE_T" "process main() { yield 5 >= 5 . }" 1
    Test-BitOp "Relational_GE_F" "process main() { yield 4 >= 5 . }" 0
    Test-BitOp "UTF8_Logic_Rel"  "process main() { int64 a = 3 . int64 b = 5 . yield (a ≼ 3 ∧ b ≽ 5) ∨ (0 ∧ 1) . }" 1

    Write-Host "`n================================================================================" -ForegroundColor Cyan
    Write-Host "  M88-P3-F SUMMARY: $passed PASSED, $failed FAILED" -ForegroundColor $(if ($failed -eq 0) { "Green" } else { "Red" })
    Write-Host "================================================================================" -ForegroundColor Cyan
    if ($failed -ne 0) { exit 1 }
} finally {
    Set-Location $origLoc
    if (Test-Path $tmpDir) { Remove-Item -Recurse -Force $tmpDir -ErrorAction SilentlyContinue }
}
