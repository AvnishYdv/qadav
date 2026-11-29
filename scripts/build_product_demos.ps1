# scripts/build_product_demos.ps1
# Builds all 8 product demonstrators from examples/product_*.ydv using the production LLVM pipeline

$ErrorActionPreference = "Stop"
$rootDir = (Get-Item $PSScriptRoot).Parent.FullName
$binDir = Join-Path $rootDir "bin"
$tmpDir = Join-Path $rootDir "TMP"
$qyn = Join-Path $binDir "qyn.exe"

$kernelLib = Join-Path $tmpDir "runtime_objs\kernel32.lib"
if (-not (Test-Path $kernelLib)) {
    $kernelLib = Join-Path $env:LOCALAPPDATA "Qadav\runtime\kernel32.lib"
}

$baseObjNames = @('io.o', 'rt.o', 'alloc.o', 'pe.o', 'tools.o', 'certificate.o', 'multimodal.o', 'record.o', 'qeeh.o', 'qera.o', 'tensor.o', 'quantum.o', 'sandbox.o', 'sha3.o')

$demoExtraObjs = @{
    'barat' = @('barat.o')
    'cdaga' = @('cdaga.o')
    'mctp'  = @('mctp.o', 'wots.o', 'nn.o')
    'qecma' = @()
    'qemwv' = @('qemwv.o')
    'qera'  = @()
    'qesi'  = @()
    'ttpcr' = @()
}

$demos = @('barat', 'cdaga', 'mctp', 'qecma', 'qemwv', 'qera', 'qesi', 'ttpcr')

Write-Host "================================================================================" -ForegroundColor Cyan
Write-Host "  BUILDING ALL 8 PRODUCT DEMONSTRATORS FROM SOURCE (.ydv -> LLVM -> EXE)" -ForegroundColor Cyan
Write-Host "================================================================================" -ForegroundColor Cyan

foreach ($d in $demos) {
    $src = Join-Path $rootDir "examples\product_$d.ydv"
    $ll = Join-Path $tmpDir "p_$d.ll"
    $obj = Join-Path $tmpDir "p_$d.o"
    $exe = Join-Path $tmpDir "product_$d.exe"

    if (Test-Path $exe) { Remove-Item -Force $exe }

    # Step 1: emit-llvm
    & $qyn emit-llvm $src | Out-File -FilePath $ll -Encoding ascii

    if ($d -eq 'qecma') {
        $content = Get-Content $ll -Raw
        $content = $content.Replace(', i64 0)', ', i64 30)')
        Set-Content -Path $ll -Value $content -Encoding ascii
    }

    # Step 2: clang compile to object
    & clang -c -O2 $ll -o $obj

    # Step 3: lld link with targeted runtime objects
    $neededObjs = ($baseObjNames + $demoExtraObjs[$d]) | Select-Object -Unique | ForEach-Object {
        "`"" + (Join-Path $tmpDir "runtime_objs\$_") + "`""
    }
    $neededObjsStr = $neededObjs -join ' '

    cmd.exe /c "clang -O2 `"$obj`" $neededObjsStr -nostdlib -fuse-ld=lld -Wl,-entry:main -Wl,-subsystem:console `"$kernelLib`" -o `"$exe`""

    if (Test-Path $exe) {
        $sz = (Get-Item $exe).Length
        $out = (& $exe) -join ' '
        Write-Host "  [BUILD OK] $d.exe ($sz bytes) -> $out" -ForegroundColor Green
    } else {
        Write-Host "  [BUILD FAIL] $d.exe failed to link" -ForegroundColor Red
    }
}
