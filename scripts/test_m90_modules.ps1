# scripts/test_m90_modules.ps1
# M90 Phase F: Standalone Module --check, Multi-Import, BOM, and Error Diagnostics Matrix
$ErrorActionPreference = "Continue"
$encNoBom = New-Object System.Text.UTF8Encoding($false)
$encBom = New-Object System.Text.UTF8Encoding($true)
$comp = ".\bin\qyn_native.exe"
$passed = 0; $failed = 0

function Assert-Eq($name, $actual, $expected) {
    if ($actual -eq $expected) { Write-Host "  [PASS] $name ($actual)"; $script:passed++ }
    else { Write-Host "  [FAIL] $name : got $actual, expected $expected"; $script:failed++ }
}

Write-Host "=== M90 STANDALONE MODULE & IMPORT MATRIX ==="
$ws = "$env:TEMP\m90_mod_ws"
New-Item -ItemType Directory -Force $ws | Out-Null

# 1. Standalone library --check (distributed.ydv, math.ydv, string.ydv)
& $comp --check internal\qadav_native\distributed.ydv 2>&1 | Out-Null
Assert-Eq "Mod_StandaloneLib_Check_Distributed" $LASTEXITCODE 0
& $comp --check stdlib\math.ydv 2>&1 | Out-Null
Assert-Eq "Mod_StandaloneLib_Check_Math" $LASTEXITCODE 0

# 2. Missing main in executable build -> code=13
& $comp internal\qadav_native\distributed.ydv -o "$ws\no_main.exe" 2>&1 | Out-Null
Assert-Eq "Mod_ExeBuild_MissingMain_13" $LASTEXITCODE 13

# 3. Missing import module -> code=12
[IO.File]::WriteAllText("$ws\miss.ydv", "import non_existent_mod_xyz`nprocess main() -> int64 { yield 0 . }`n", $encNoBom)
& $comp --check "$ws\miss.ydv" 2>&1 | Out-Null
Assert-Eq "Mod_MissingImport_12" $LASTEXITCODE 12

# 4. Circular import -> code=11
[IO.File]::WriteAllText("$ws\cyc_a.ydv", "import cyc_b`nprocess fa() -> int64 { yield 1 . }`n", $encNoBom)
[IO.File]::WriteAllText("$ws\cyc_b.ydv", "import cyc_a`nprocess fb() -> int64 { yield 2 . }`n", $encNoBom)
& $comp -I $ws --check "$ws\cyc_a.ydv" 2>&1 | Out-Null
Assert-Eq "Mod_CircularImport_11" $LASTEXITCODE 11

# 5. Duplicate import (diamond) -> PASS
[IO.File]::WriteAllText("$ws\base_m.ydv", "process base_fn() -> int64 { yield 21 . }`n", $encNoBom)
[IO.File]::WriteAllText("$ws\left_m.ydv", "import base_m`nprocess left_fn() -> int64 { yield base_fn() . }`n", $encNoBom)
[IO.File]::WriteAllText("$ws\right_m.ydv", "import base_m`nprocess right_fn() -> int64 { yield base_fn() . }`n", $encNoBom)
[IO.File]::WriteAllText("$ws\top_m.ydv", "import left_m`nimport right_m`nprocess main() -> int64 { yield left_fn() + right_fn() . }`n", $encNoBom)
& $comp -I $ws "$ws\top_m.ydv" -o "$ws\top_m.exe" 2>&1 | Out-Null
Assert-Eq "Mod_DiamondImport_Build" $LASTEXITCODE 0
if ($LASTEXITCODE -eq 0) {
    & "$ws\top_m.exe"
    Assert-Eq "Mod_DiamondImport_Run_42" $LASTEXITCODE 42
}

# 6. BOM source + multi-import with BOM module -> PASS
[IO.File]::WriteAllText("$ws\bom_lib.ydv", "process bom_val() -> int64 { yield 7 . }`n", $encBom)
[IO.File]::WriteAllText("$ws\bom_main.ydv", "import string`nimport bom_lib`nprocess main() -> int64 {`n  when str_byte_len(`"abc`") == 3 && bom_val() == 7 { yield 0 . }`n  yield 1 .`n}`n", $encBom)
& $comp -I $ws "$ws\bom_main.ydv" -o "$ws\bom_main.exe" 2>&1 | Out-Null
Assert-Eq "Mod_BomMultiImport_Build" $LASTEXITCODE 0
if ($LASTEXITCODE -eq 0) {
    & "$ws\bom_main.exe"
    Assert-Eq "Mod_BomMultiImport_Run" $LASTEXITCODE 0
}

# 7. Invalid imported symbol -> code=6
[IO.File]::WriteAllText("$ws\bad_sym.ydv", "import math`nprocess main() -> int64 { yield nonexistent_math_fn(1) . }`n", $encNoBom)
& $comp --check "$ws\bad_sym.ydv" 2>&1 | Out-Null
Assert-Eq "Mod_InvalidImportedSymbol_6" $LASTEXITCODE 6

Remove-Item $ws -Recurse -Force -ErrorAction SilentlyContinue
Write-Host "=== M90 MODULES SUMMARY: $passed PASSED, $failed FAILED ==="
if ($failed -gt 0) { exit 1 }
exit 0
