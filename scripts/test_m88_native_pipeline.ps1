# scripts/test_m88_native_pipeline.ps1
# M88 Prompt 2 End-to-End Verification Suite for Qadav-Native Compiler (compiler/qyn_native.ydv)
# Tests real .ydv source -> qyn_native_e2e.exe -> PE32+ .exe -> real Windows execution!

$ErrorActionPreference = "Stop"
$rootDir = Resolve-Path (Join-Path $PSScriptRoot "..")
$tmpDir = Join-Path $rootDir "TMP\m88_e2e"
$origLoc = Get-Location

try {
    if (Test-Path $tmpDir) { Remove-Item -Recurse -Force $tmpDir }
    New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null

    Write-Host "================================================================================" -ForegroundColor Cyan
    Write-Host "  M88-L: QADAV-NATIVE COMPILER END-TO-END PIPELINE VERIFICATION" -ForegroundColor Cyan
    Write-Host "================================================================================" -ForegroundColor Cyan

    # 1. Build compiler/qyn_native.ydv -> qyn_native_e2e.exe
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
    if ($LASTEXITCODE -ne 0) { throw "clang failed to compile qyn_native.ydv" }

    $rtObjs = @(
        (Join-Path $rootDir "TMP\runtime_objs\io.o"),
        (Join-Path $rootDir "TMP\runtime_objs\rt.o"),
        (Join-Path $rootDir "TMP\runtime_objs\pe.o"),
        (Join-Path $rootDir "TMP\runtime_objs\alloc.o")
    ) -join " "
    $kernelLib = Join-Path $rootDir "TMP\runtime_objs\kernel32.lib"
    cmd.exe /c "clang -O2 `"$objPath`" $rtObjs -nostdlib -fuse-ld=lld -Wl,-entry:main -Wl,-subsystem:console `"$kernelLib`" -o `"$s1Exe`""
    if (-not (Test-Path $s1Exe)) { throw "Failed to link qyn_stage1.exe" }
    cmd.exe /c "`"$s1Exe`" --stdin < `"$(Join-Path $rootDir 'compiler\qyn_native.ydv')`" > `"$compilerExe`""
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $compilerExe)) { throw "Failed to compile qyn_native.ydv with Stage 1" }
    Write-Host "[BUILD PASS] qyn_native_e2e.exe built natively via Stage 1 ($((Get-Item $compilerExe).Length) bytes)" -ForegroundColor Green

    Set-Location $tmpDir

    # 2. Mode 2 built-in self-test (no qyn_input.ydv)
    $selfOut = & $compilerExe
    if ($LASTEXITCODE -ne 0) { throw "Built-in self-test failed with exit $LASTEXITCODE" }
    Write-Host "[PASS] Mode 2 Built-in Self-Test: exit=0 out=$($selfOut -join ',')" -ForegroundColor Green

    $passed = 0
    $failed = 0

    function Test-NativeCompile([string]$name, [string]$src, [int]$expectedExit, [bool]$expectCompileFail = $false) {
        $inFile = Join-Path $tmpDir "qyn_input.ydv"
        $outFile = Join-Path $tmpDir "out_$name.exe"
        if (Test-Path $outFile) { Remove-Item $outFile -Force }
        [System.IO.File]::WriteAllText($inFile, $src, [System.Text.UTF8Encoding]::new($false))

        cmd.exe /c "`"$compilerExe`" --stdin < `"$inFile`" > `"$outFile`""
        $compRc = $LASTEXITCODE

        if ($expectCompileFail) {
            if ($compRc -ne 0) {
                Write-Host "  [PASS] $name (Negative trapped: compiler rc=$compRc)" -ForegroundColor Green
                $script:passed++
                return
            } else {
                Write-Host "  [FAIL] $name (Expected compile error, got rc=0)" -ForegroundColor Red
                $script:failed++
                return
            }
        }

        if ($compRc -ne 0 -or -not (Test-Path $outFile)) {
            Write-Host "  [FAIL] $name (Compile failed rc=$compRc)" -ForegroundColor Red
            $script:failed++
            return
        }

        # Validate PE32+ header bytes
        $bytes = [System.IO.File]::ReadAllBytes($outFile)
        if ($bytes.Length -lt 66 -or $bytes[0] -ne 0x4D -or $bytes[1] -ne 0x5A -or $bytes[64] -ne 0x50 -or $bytes[65] -ne 0x45) {
            $preview = ($bytes | Select-Object -First 16) -join ','
            Write-Host "  [FAIL] $name (Invalid PE32+ signature, len=$($bytes.Length) bytes=$preview)" -ForegroundColor Red
            $script:failed++
            return
        }

        $pRun = Start-Process -FilePath $outFile -NoNewWindow -PassThru -Wait
        $actualExit = $pRun.ExitCode
        if ($actualExit -eq $expectedExit) {
            Write-Host "  [PASS] $name -> exit=$actualExit (expected=$expectedExit, PE32+=$($bytes.Length)B)" -ForegroundColor Green
            $script:passed++
        } else {
            Write-Host "  [FAIL] $name -> exit=$actualExit (expected=$expectedExit)" -ForegroundColor Red
            $script:failed++
        }
    }

    Write-Host "`n--- Group A: Generalized CallN (0, 1, 5, 6, 8, 16, 32, 64, 100 args + nested + rec) ---" -ForegroundColor Yellow
    Test-NativeCompile "Call0" "process f0() { yield 42 . } process main() { yield f0() . }" 42
    Test-NativeCompile "Call1" "process f1(int64 a) { yield a + 5 . } process main() { yield f1(37) . }" 42
    Test-NativeCompile "Call2_order" "process sub2(int64 a, int64 b) { yield a - b . } process main() { yield sub2(100, 25) . }" 75
    Test-NativeCompile "Call5" "process f5(int64 a, int64 b, int64 c, int64 d, int64 e) { yield a+b+c+d+e . } process main() { yield f5(1,2,3,4,5) . }" 15

    foreach ($n in @(6, 8, 16, 32, 64, 100)) {
        $pList = (1..$n | ForEach-Object { "int64 p$_" }) -join ", "
        $sumExpr = (1..$n | ForEach-Object { "p$_" }) -join " + "
        $aList = (1..$n) -join ", "
        $exp = [int]($n * ($n + 1) / 2)
        $srcN = "process fn_$n($pList) { yield $sumExpr . } process main() { yield fn_$n($aList) . }"
        Test-NativeCompile "Call$n" $srcN $exp
    }

    Test-NativeCompile "Call_Nested" "process inc(int64 x) { yield x + 1 . } process add2(int64 a, int64 b) { yield a + b . } process main() { yield add2(inc(10), inc(30)) . }" 42
    Test-NativeCompile "Call_Recursive_Fact5" "process fact(int64 n) { when n < 2 { yield 1 . } yield n * fact(n - 1) . } process main() { yield fact(5) . }" 120

    Write-Host "`n--- Group B/C: UTF-8 Qadav Syntax, Precedence, Locals, Scopes & Negative Diagnostics ---" -ForegroundColor Yellow
    Test-NativeCompile "UTF8_Qadav_Precedence" "process main() ⟦ int64 x ↦ 2 ⊕ 3 ⊗ 4 · yield x · ⟧" 14
    Test-NativeCompile "Lexical_Scope_Shadow" "process main() { int64 x = 10 . when 1 == 1 { int64 x = 32 . yield x . } yield x . }" 32
    Test-NativeCompile "Neg_Invalid_Token" "process main() { int64 x = @ . yield x . }" 0 $true
    Test-NativeCompile "Neg_Duplicate_Decl" "process main() { int64 x = 1 . int64 x = 2 . yield x . }" 0 $true
    Test-NativeCompile "Neg_Undefined_Var" "process main() { yield unknown_var . }" 0 $true
    Test-NativeCompile "Neg_Arity_Mismatch" "process f2(int64 a, int64 b) { yield a + b . } process main() { yield f2(1) . }" 0 $true

    Write-Host "`n--- Group D/E: Control Flow (when/otherwise, nested, cycle, nested cycle, early yield) ---" -ForegroundColor Yellow
    Test-NativeCompile "When_True" "process main() { when 5 > 3 { yield 77 . } otherwise { yield 11 . } yield 0 . }" 77
    Test-NativeCompile "When_False" "process main() { when 2 > 9 { yield 77 . } otherwise { yield 99 . } yield 0 . }" 99
    Test-NativeCompile "Cycle_Sum10" "process main() { int64 s = 0 . int64 i = 1 . cycle i < 11 { s = s + i . i = i + 1 . } yield s . }" 55
    Test-NativeCompile "Cycle_Nested" "process main() { int64 s = 0 . int64 i = 0 . cycle i < 4 { int64 j = 0 . cycle j < 3 { s = s + 1 . j = j + 1 . } i = i + 1 . } yield s . }" 12
    Test-NativeCompile "Cycle_With_Calls" "process sq(int64 x) { yield x * x . } process main() { int64 s = 0 . int64 i = 1 . cycle i < 5 { s = s + sq(i) . i = i + 1 . } yield s . }" 30

    Write-Host "`n================================================================================" -ForegroundColor Cyan
    Write-Host "  M88-L PIPELINE SUMMARY: $passed PASSED, $failed FAILED" -ForegroundColor Green
    Write-Host "================================================================================" -ForegroundColor Cyan
    if ($failed -gt 0) { exit 1 }
    exit 0
} finally {
    Set-Location $origLoc
    if (Test-Path $tmpDir) { Remove-Item -Recurse -Force $tmpDir -ErrorAction SilentlyContinue }
}
