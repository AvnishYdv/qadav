# scripts/test_m88_p3_selfhost.ps1
# M88-P3 True Self-Hosting Bootstrap Verification: Stage0 -> Stage1 -> Stage2 -> Stage3
# Verifies deterministic Stage2 == Stage3 SHA256 and Stage3 end-to-end compilation of Qadav programs.

$ErrorActionPreference = "Stop"
$rootDir = Resolve-Path (Join-Path $PSScriptRoot "..")
$tmpDir = Join-Path $rootDir "TMP\m88_p3_selfhost"
$origLoc = Get-Location

try {
    if (Test-Path $tmpDir) { Remove-Item -Recurse -Force $tmpDir }
    New-Item -ItemType Directory -Path $tmpDir -Force | Out-Null

    Write-Host "================================================================================" -ForegroundColor Cyan
    Write-Host "  M88-P3: TRUE SELF-HOSTING BOOTSTRAP (STAGE 1 -> STAGE 2 -> STAGE 3)" -ForegroundColor Cyan
    Write-Host "================================================================================" -ForegroundColor Cyan

    # Stage 0 -> Stage 1 (using bin/qyn.exe + clang/lld)
    $llPath = Join-Path $tmpDir "qn.ll"
    $objPath = Join-Path $tmpDir "qn.o"
    $stage1Exe = Join-Path $tmpDir "qyn_native_stage1.exe"
    $stage2Exe = Join-Path $tmpDir "qyn_native_stage2.exe"
    $stage3Exe = Join-Path $tmpDir "qyn_native_stage3.exe"
    $stage4Exe = Join-Path $tmpDir "qyn_native_stage4.exe"
    $bootPath = Join-Path $rootDir "compiler\qyn_stage1_boot.ydv"
    $srcPath = Join-Path $rootDir "compiler\qyn_native.ydv"

    & (Join-Path $rootDir "bin\qyn.exe") emit-llvm $bootPath | Out-File -FilePath $llPath -Encoding ascii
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
    cmd.exe /c "clang -O2 `"$objPath`" $rtObjs -nostdlib -fuse-ld=lld -Wl,-entry:main -Wl,-subsystem:console `"$kernelLib`" -o `"$stage1Exe`""
    if (-not (Test-Path $stage1Exe)) { throw "Failed to link Stage 1" }
    Write-Host "[PASS] Stage 1 built ($((Get-Item $stage1Exe).Length) bytes)" -ForegroundColor Green

    # Stage 1 -> Stage 2 (Qadav-native, NO clang/lld/PowerShell compiler)
    cmd.exe /c "`"$stage1Exe`" --stdin < `"$srcPath`" > `"$stage2Exe`""
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $stage2Exe)) {
        throw "Stage 1 -> Stage 2 self-compilation failed rc=$LASTEXITCODE"
    }
    Write-Host "[PASS] Stage 1 -> Stage 2 compiled ($((Get-Item $stage2Exe).Length) bytes)" -ForegroundColor Green

    # Stage 2 -> Stage 3 (Qadav-native self-compiled compiling itself!)
    cmd.exe /c "`"$stage2Exe`" --stdin < `"$srcPath`" > `"$stage3Exe`""
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $stage3Exe)) {
        throw "Stage 2 -> Stage 3 self-compilation failed rc=$LASTEXITCODE"
    }
    Write-Host "[PASS] Stage 2 -> Stage 3 compiled ($((Get-Item $stage3Exe).Length) bytes)" -ForegroundColor Green

    # Stage 3 -> Stage 4 (Fixed-point verification: Stage 3 == Stage 4)
    cmd.exe /c "`"$stage3Exe`" --stdin < `"$srcPath`" > `"$stage4Exe`""
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path $stage4Exe)) {
        throw "Stage 3 -> Stage 4 self-compilation failed rc=$LASTEXITCODE"
    }
    Write-Host "[PASS] Stage 3 -> Stage 4 compiled ($((Get-Item $stage4Exe).Length) bytes)" -ForegroundColor Green

    $h3 = (Get-FileHash $stage3Exe -Algorithm SHA256).Hash
    $h4 = (Get-FileHash $stage4Exe -Algorithm SHA256).Hash
    Write-Host "  Stage 3 SHA256: $h3"
    Write-Host "  Stage 4 SHA256: $h4"
    if ($h3 -ne $h4) { throw "Stage 3 and Stage 4 hashes do NOT match!" }
    Write-Host "[PASS] Deterministic Fixed-Point Bootstrap: Stage 3 == Stage 4 (SHA256 match)" -ForegroundColor Green

    # Verify Stage 3 Mode 2 Built-in Self-Test
    & $stage3Exe
    if ($LASTEXITCODE -ne 0) { throw "Stage 3 Mode 2 failed rc=$LASTEXITCODE" }
    Write-Host "[PASS] Stage 3 Mode 2 Built-in Self-Test: exit=0" -ForegroundColor Green

    # Verify Stage 3 compiles and executes Qadav programs
    Set-Location $tmpDir
    $passed = 0
    $failed = 0
    function Test-Stage3([string]$name, [string]$src, [int]$expectedExit, [bool]$expectFail = $false) {
        $inFile = Join-Path $tmpDir "s3_in.ydv"
        $outFile = Join-Path $tmpDir "s3_$name.exe"
        [System.IO.File]::WriteAllText($inFile, $src, [System.Text.UTF8Encoding]::new($false))
        cmd.exe /c "`"$stage3Exe`" --stdin < `"$inFile`" > `"$outFile`""
        $rc = $LASTEXITCODE
        if ($expectFail) {
            if ($rc -ne 0) {
                Write-Host "  [PASS] Stage3 $name (Negative trapped rc=$rc)" -ForegroundColor Green
                $script:passed++
            } else {
                Write-Host "  [FAIL] Stage3 $name (Expected error, got rc=0)" -ForegroundColor Red
                $script:failed++
            }
            return
        }
        if ($rc -ne 0) {
            Write-Host "  [FAIL] Stage3 $name (Compile rc=$rc)" -ForegroundColor Red
            $script:failed++
            return
        }
        & $outFile
        $erc = $LASTEXITCODE
        if ($erc -eq $expectedExit) {
            Write-Host "  [PASS] Stage3 $name -> exit=$erc" -ForegroundColor Green
            $script:passed++
        } else {
            Write-Host "  [FAIL] Stage3 $name -> exit=$erc (expected=$expectedExit)" -ForegroundColor Red
            $script:failed++
        }
    }

    Test-Stage3 "Call8"       "process sum8(int64 a,int64 b,int64 c,int64 d,int64 e,int64 f,int64 g,int64 h){yield a+b+c+d+e+f+g+h.} process main(){yield sum8(1,2,3,4,5,6,7,8).}" 36
    Test-Stage3 "Fact5"       "process fact(int64 n){when n<=1{yield 1.} yield n*fact(n-1).} process main(){yield fact(5).}" 120
    Test-Stage3 "Cycle10"     "process main(){int64 s=0. int64 i=1. cycle i<=10{s=s+i. i=i+1.} yield s.}" 55
    Test-Stage3 "Bitwise"     "process main(){yield ((255 & 15) | 240) ^ (1 << 4).}" 239
    Test-Stage3 "UTF8_Logic"  "process main(){yield (3 ≼ 3 ∧ 5 ≽ 4) ∨ 0.}" 1
    Test-Stage3 "Neg_Arity"   "process f(int64 a){yield a.} process main(){yield f(1,2).}" 0 $true

    Write-Host "`n================================================================================" -ForegroundColor Cyan
    Write-Host "  M88-P3 SELF-HOSTING SUMMARY: $passed PASSED, $failed FAILED (Stage2 == Stage3)" -ForegroundColor $(if ($failed -eq 0) { "Green" } else { "Red" })
    Write-Host "================================================================================" -ForegroundColor Cyan
    if ($failed -ne 0) { exit 1 }
} finally {
    Set-Location $origLoc
    if (Test-Path $tmpDir) { Remove-Item -Recurse -Force $tmpDir -ErrorAction SilentlyContinue }
}
