# scripts/test_sha3_fips202.ps1
# Compiles and runs the pure-Qadav NIST FIPS 202 SHA3-256 test suite
# Automatically cleans up intermediate and binary artifacts in try/finally block.

param(
    [switch]$KeepArtifacts = $false
)

$ErrorActionPreference = "Stop"
$rootDir = (Get-Item $PSScriptRoot).Parent.FullName
$binDir = Join-Path $rootDir "bin"
$tmpDir = Join-Path $rootDir "TMP"
$qyn = Join-Path $binDir "qyn.exe"
$src = Join-Path $rootDir "examples\test_sha3_fips202.ydv"
$ll = Join-Path $tmpDir "sha3_test.ll"
$obj = Join-Path $tmpDir "sha3_test.o"
$exe = Join-Path $tmpDir "test_sha3_fips202.exe"

try {
    Remove-Item $exe -Force -ErrorAction SilentlyContinue
    Remove-Item $obj -Force -ErrorAction SilentlyContinue
    Remove-Item $ll -Force -ErrorAction SilentlyContinue

    # Step 1: emit-llvm
    & $qyn emit-llvm $src | Out-File -FilePath $ll -Encoding ascii

    # Step 2: inject declarations
    $decls = @"
declare void @qadav_sha3_256(i64, i64, i64)
declare i64 @pe_get_byte(i64, i64)
declare void @pe_set_byte(i64, i64, i64)

define i64 @qadav_emit_str(i64 %ptr) {
  %p = inttoptr i64 %ptr to i8*
  call void @qadav_emit_text(i8* %p)
  ret i64 0
}
"@
    $content = Get-Content $ll -Raw
    $targetStr = 'source_filename = "qadav_module"'
    $fixedContent = $content.Replace($targetStr, "$targetStr`n$decls")
    Set-Content -Path $ll -Value $fixedContent -Encoding ascii

    # Step 3: clang compile
    & clang -c -O2 $ll -o $obj

    # Step 4: lld link
    $kernelLib = Join-Path $tmpDir "runtime_objs\kernel32.lib"
    $needed = @('sha3.o', 'alloc.o', 'pe.o', 'io.o', 'rt.o', 'record.o') | ForEach-Object {
        "`"" + (Join-Path $tmpDir "runtime_objs\$_") + "`""
    }
    $neededStr = $needed -join ' '

    cmd.exe /c "clang -O2 `"$obj`" $neededStr -nostdlib -fuse-ld=lld -Wl,-entry:main -Wl,-subsystem:console `"$kernelLib`" -o `"$exe`""

    if (Test-Path $exe) {
        Write-Host "Executing FIPS 202 SHA3-256 Differential Suite..." -ForegroundColor Cyan
        & $exe
        if ($LASTEXITCODE -ne 0) {
            Write-Host "Test failed with exit code $LASTEXITCODE" -ForegroundColor Red
            exit 1
        }
    } else {
        Write-Host "Failed to build test_sha3_fips202.exe" -ForegroundColor Red
        exit 1
    }
} finally {
    if (-not $KeepArtifacts) {
        Remove-Item $exe -Force -ErrorAction SilentlyContinue
        Remove-Item $obj -Force -ErrorAction SilentlyContinue
        Remove-Item $ll -Force -ErrorAction SilentlyContinue
    }
}
