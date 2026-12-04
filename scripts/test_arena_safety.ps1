# scripts/test_arena_safety.ps1
# Pure-Qadav Arena Memory Safety, Alignment, UAF & Double-Destroy Suite via qyn_native.exe --ir-backend
$ErrorActionPreference = "Stop"
$rootDir = (Get-Item $PSScriptRoot).Parent.FullName
$qyn = Join-Path $rootDir "bin\qyn_native.exe"
$stdlibDir = Join-Path $rootDir "stdlib"
$arenaTestDir = Join-Path $rootDir "TMP\arena_tests"
New-Item -ItemType Directory -Path $arenaTestDir -Force | Out-Null

$src = @'
import memory;
import memory_ai;

process main() -> int64 {
    // 1. ArenaPlan + 16-byte aligned allocation + double-free trap
    int64 bytes = mem_plan_arena_bytes(4, 128);
    when bytes <= 0 || (bytes % 16) != 0 { yield 1; }
    ArenaPlan a = mem_arena_new(bytes);
    array<float64> v1 = mem_arena_alloc_f64(a, 64);
    v1[0] = 42.0;
    when v1[0] != 42.0 { yield 2; }
    when mem_arena_free(a) != 0 { yield 3; }
    when mem_arena_free(a) != (0 - 1) { yield 4; }

    // 2. QRegion reset/destroy + SafeBuffer UAF/Double-Free/OOB
    QRegion r = region_new(256);
    int64 p1 = region_alloc(r, 64);
    when p1 == 0 || (p1 % 16) != 0 { yield 5; }
    when region_reset(r) != 0 { yield 6; }
    when region_destroy(r) != 0 { yield 7; }
    when region_destroy(r) != (0 - 2) { yield 8; }

    SafeBuffer sb = sbuf_new(16);
    when sbuf_set_byte(sb, 0, 77) != 0 { yield 9; }
    when sbuf_get_byte(sb, 0) != 77 { yield 10; }
    when sbuf_get_byte(sb, 16) != (0 - 1) { yield 11; }
    when sbuf_free(sb) != 0 { yield 12; }
    when sbuf_get_byte(sb, 0) != (0 - 1) { yield 13; }
    when sbuf_free(sb) != (0 - 2) { yield 14; }

    emit "PASS: Pure-Qadav Arena, QRegion & SafeBuffer safety invariants verified.\n";
    yield 0;
}
'@

$ydv = Join-Path $arenaTestDir "arena_safety.ydv"
$exe = Join-Path $arenaTestDir "arena_safety.exe"
[System.IO.File]::WriteAllText($ydv, $src, [System.Text.Encoding]::UTF8)
& $qyn $ydv -I $stdlibDir --ir-backend -o $exe
if ($LASTEXITCODE -ne 0) { throw "Compilation failed: $LASTEXITCODE" }
& $exe
if ($LASTEXITCODE -ne 0) { throw "Execution failed: $LASTEXITCODE" }
Remove-Item $arenaTestDir -Recurse -Force -ErrorAction SilentlyContinue
exit 0
