# scripts/test_m96_unified_compiler.ps1
# M96 Unified IR Compiler, Dynamic Stack Frame (50-var spill), .bss Linker & Security Suite

$ErrorActionPreference = 'Continue'
$utf8NoBom = [System.Text.UTF8Encoding]::new($false)
$rootDir   = Resolve-Path (Join-Path $PSScriptRoot '..')
$compiler  = Join-Path $rootDir 'bin\qyn_native.exe'
if (-not (Test-Path $compiler)) { throw "Missing compiler: $compiler" }

$workDir = Join-Path $rootDir 'tmp_m96_test'
$compDir = Join-Path $rootDir 'compiler'
New-Item -ItemType Directory -Path $workDir -Force | Out-Null

$passed = 0
$failed = 0

function Assert-Cond($cond, $name, $detail) {
    if ($cond) {
        Write-Host "[PASS] $name ($detail)"
        $script:passed++
    } else {
        Write-Host "[FAIL] $name ($detail)"
        $script:failed++
    }
}

try {
    # -------------------------------------------------------------------------
    # TEST 1: Unified Default Path (no --ir-backend) vs --legacy-emitter
    # Covers: <<, >>, !=, <=, >=, break, continue, 6-arg Win64 ABI, fib
    # -------------------------------------------------------------------------
    $prog1 = @'
process sum6(int64 a, int64 b, int64 c, int64 d, int64 e, int64 f) -> int64 {
    yield a + b + c + d + e + f .
}
process fib(int64 n) -> int64 {
    when n <= 1 { yield n . }
    yield fib(n - 1) + fib(n - 2) .
}
process main() -> int64 {
    int64 s = 0 .
    int64 i = 0 .
    cycle i < 10 {
        i = i + 1 .
        when i == 3 { continue . }
        when i >= 7 { break . }
        s = s + i .
    }
    int64 sh = (4 << 2) + (16 >> 2) .
    int64 cmp = 0 .
    when sh != 19 { cmp = 1 . }
    yield sum6(1, 2, 3, 4, 10, 22) + fib(6) + s + sh + cmp .
}
'@
    # s = 1+2+4+5+6 = 18; sh = 16+4 = 20; cmp = 1; sum6 = 42; fib(6) = 8 => 42+8+18+20+1 = 89
    $p1Path = Join-Path $workDir 'p1.ydv'
    [IO.File]::WriteAllText($p1Path, $prog1, $utf8NoBom)

    $defOut = (& $compiler $p1Path -o (Join-Path $workDir 'p1_def.exe') 2>&1) -join "`n"
    $bDef = $LASTEXITCODE
    & (Join-Path $workDir 'p1_def.exe'); $eDef = $LASTEXITCODE

    & $compiler --legacy-emitter $p1Path -o (Join-Path $workDir 'p1_leg.exe') | Out-Null
    $bLeg = $LASTEXITCODE
    & (Join-Path $workDir 'p1_leg.exe'); $eLeg = $LASTEXITCODE

    Assert-Cond ($bDef -eq 0 -and $bLeg -eq 0 -and $eDef -eq 89 -and $eLeg -eq 89 -and $defOut -match '\[IR-BACKEND\]') `
        "Unified Default IR Path vs --legacy-emitter (shifts/cmps/break/continue/fib/6-arg)" "b=($bDef,$bLeg) exit=($eDef,$eLeg)"

    # -------------------------------------------------------------------------
    # TEST 2: Explicit code=24 Diagnostic (No Silent Fallback)
    # -------------------------------------------------------------------------
    $recSrc = @'
record Pair { a = int64 . b = int64 . }
process main() -> int64 {
    Pair p = record_init Pair { a = 1 . b = 2 . } .
    yield p.a + p.b .
}
'@
    $recPath = Join-Path $workDir 'rec_unsup.ydv'
    [IO.File]::WriteAllText($recPath, $recSrc, $utf8NoBom)
    & $compiler --ir-backend $recPath -o (Join-Path $workDir 'rec_unsup.exe') 2>$null | Out-Null
    $unsupRc = $LASTEXITCODE
    Assert-Cond ($unsupRc -eq 24) "Explicit code=24 diagnostic on unsupported IR feature (no silent fallback)" "rc=$unsupRc"

    # -------------------------------------------------------------------------
    # TEST 3: Extreme Spill Pressure (50 live variables -> frame_sz > 520!) + 1MB stack guard
    # -------------------------------------------------------------------------
    $sb50 = [System.Text.StringBuilder]::new()
    [void]$sb50.AppendLine("process add2(int64 a, int64 b) -> int64 { yield a + b . }")
    [void]$sb50.AppendLine("process main() -> int64 {")
    for ($v=0; $v -lt 50; $v++) { [void]$sb50.AppendLine("    int64 x$v = 1 .") }
    $sumExpr = (0..49 | ForEach-Object { "x$_" }) -join " + "
    [void]$sb50.AppendLine("    int64 tot = $sumExpr .")
    [void]$sb50.AppendLine("    yield add2(tot, 7) .")
    [void]$sb50.AppendLine("}")
    $p50Path = Join-Path $workDir 'p50.ydv'
    [IO.File]::WriteAllText($p50Path, $sb50.ToString(), $utf8NoBom)

    $p50Out = (& $compiler $p50Path -o (Join-Path $workDir 'p50_def.exe') 2>&1) -join "`n"
    $b50Def = $LASTEXITCODE
    & (Join-Path $workDir 'p50_def.exe'); $e50Def = $LASTEXITCODE
    & $compiler --legacy-emitter $p50Path -o (Join-Path $workDir 'p50_leg.exe') | Out-Null
    & (Join-Path $workDir 'p50_leg.exe'); $e50Leg = $LASTEXITCODE

    Assert-Cond ($b50Def -eq 0 -and $e50Def -eq 57 -and $e50Leg -eq 57 -and $p50Out -match '\[IR-BACKEND\]') `
        "50-live-var spill stress + dynamic stack frame (>520 B)" "exit=($e50Def,$e50Leg)"

    # -------------------------------------------------------------------------
    # TEST 4: Dynamic ALLOCA (2048 B) + >1MB Stack-Frame Cap (-2)
    # -------------------------------------------------------------------------
    $stkSrc = @'
import qyn_ir .
import qyn_regalloc .

process main() -> int64 {
    IRModule m = ir_mod_new(1, 5) .
    ir_set_vreg_ty(m, 0, 3) . ir_set_vreg_ty(m, 1, 1) . ir_set_vreg_ty(m, 2, 1) .
    ir_emit(m, 17, 3, 0, -1, -1, 0, 2048) .
    ir_emit(m, 1, 1, 1, -1, -1, 0, 42) .
    ir_emit(m, 16, 1, -1, 0, 1, 0, 0) .
    ir_emit(m, 15, 1, 2, 0, -1, 0, 0) .
    ir_emit(m, 21, 1, -1, 2, -1, 0, 0) .
    RegAllocResult ra = regalloc_run(m, 5) .
    int64 buf = VirtualAlloc(0, 4096, 12288, 4) .
    int64 clen = ir_codegen_x64(m, ra, buf, 8256) .
    int64 wr = pe_write_standalone_exe(buf, clen, "tmp_m96_test/alloca2k.exe") .

    IRModule m_ov = ir_mod_new(1, 2) .
    ir_set_vreg_ty(m_ov, 0, 3) .
    ir_emit(m_ov, 17, 3, 0, -1, -1, 0, 2000000) .
    ir_emit(m_ov, 21, 1, -1, 0, -1, 0, 0) .
    RegAllocResult ra_ov = regalloc_run(m_ov, 5) .
    int64 ov_rc = ir_codegen_x64(m_ov, ra_ov, buf, 0) .

    when clen > 0 && wr == 0 && ov_rc == -2 { yield 0 . }
    yield 1 .
}
'@
    $stkPath = Join-Path $compDir 'tmp_m96_stk.ydv'
    $stkExe  = Join-Path $workDir 't_stk.exe'
    [System.IO.File]::WriteAllText($stkPath, $stkSrc, $utf8NoBom)
    & $compiler $stkPath -o $stkExe | Out-Null
    $sb = $LASTEXITCODE; $sr = -1; $a2kExit = -1
    if ($sb -eq 0) { & $stkExe; $sr = $LASTEXITCODE }
    if ($sr -eq 0) { & (Join-Path $workDir 'alloca2k.exe'); $a2kExit = $LASTEXITCODE }
    Assert-Cond ($sb -eq 0 -and $sr -eq 0 -and $a2kExit -eq 42) `
        "Dynamic 2KB ALLOCA frame + >1MB stack guard (-2)" "b=$sb r=$sr alloca2k=$a2kExit"

    # -------------------------------------------------------------------------
    # TEST 5: Malformed Input / Security Rejection
    # -------------------------------------------------------------------------
    $malPath = Join-Path $workDir 'mal.ydv'
    [IO.File]::WriteAllText($malPath, 'process main() -> int64 { yield @@@ . }', $utf8NoBom)
    & $compiler $malPath -o (Join-Path $workDir 'mal.exe') 2>$null | Out-Null
    $malRc = $LASTEXITCODE
    Assert-Cond ($malRc -ne 0 -and -not (Test-Path (Join-Path $workDir 'mal.exe'))) `
        "Malformed source fails safely without emitting PE" "rc=$malRc"

    # -------------------------------------------------------------------------
    # TEST 6: Multi-Object COFF Linker .bss Section Merging & Zero-Init
    # -------------------------------------------------------------------------
    $bssSrc = @'
import qyn_ir .
import qyn_linker .

process main() -> int64 {
    // Build ob_bss.obj manually: 1 section (.bss, 16 bytes), 1 symbol "bss_slot" in string table (off 4)
    int64 ob = VirtualAlloc(0, 512, 12288, 4) .
    // COFF header: Machine=0x8664, NumSec=1, SymOff=60, NumSym=1
    pe_set_u16(ob, 0, 34404) . pe_set_u16(ob, 2, 1) .
    pe_set_u32(ob, 8, 60) . pe_set_u32(ob, 12, 1) .
    // Section header at 20: ".bss", SizeOfRawData=16 at 36, Characteristics=0xC0000080 at 56
    pe_set_byte(ob, 20, 46) . pe_set_byte(ob, 21, 98) . pe_set_byte(ob, 22, 115) . pe_set_byte(ob, 23, 115) .
    pe_set_u32(ob, 28, 16) . pe_set_u32(ob, 36, 16) . pe_set_u32(ob, 56, 3221225600) .
    // Symbol at 60: long name (0, str_off=4), val=0, sec=1, sc=2
    pe_set_u32(ob, 60, 0) . pe_set_u32(ob, 64, 4) .
    pe_set_u32(ob, 68, 0) . pe_set_u16(ob, 72, 1) . pe_set_byte(ob, 76, 2) .
    // String table at 78: size=13, "bss_slot\0" at 82
    pe_set_u32(ob, 78, 13) .
    pe_set_byte(ob, 82, 98) . pe_set_byte(ob, 83, 115) . pe_set_byte(ob, 84, 115) . pe_set_byte(ob, 85, 95) .
    pe_set_byte(ob, 86, 115) . pe_set_byte(ob, 87, 108) . pe_set_byte(ob, 88, 111) . pe_set_byte(ob, 89, 116) .
    pe_set_byte(ob, 90, 0) .
    int64 h1 = CreateFileA("tmp_m96_test/ob_bss.obj", 1073741824, 0, 0, 2, 128, 0) .
    int64 wr1 = VirtualAlloc(0, 16, 12288, 4) .
    WriteFile(h1, ob, 91, wr1, 0) . CloseHandle(h1) .

    // Build ob_main.obj: mov eax, [rip+disp32]; add eax, 77; ret (reads zero-init .bss slot + 77 => 77)
    int64 t = VirtualAlloc(0, 64, 12288, 4) .
    // 8b 05 00000000 (mov eax, [rip+0]) -> disp32 at off 2
    pe_set_byte(t, 0, 139) . pe_set_byte(t, 1, 5) .
    // 83 c0 4d (add eax, 77)
    pe_set_byte(t, 6, 131) . pe_set_byte(t, 7, 192) . pe_set_byte(t, 8, 77) .
    // c3 (ret)
    pe_set_byte(t, 9, 195) .

    int64 sd = VirtualAlloc(0, 64, 12288, 4) .
    pe_set_u64(sd, 0, t) . pe_set_u64(sd, 8, 10) .
    int64 syms = VirtualAlloc(0, 128, 12288, 4) .
    pe_set_u64(syms, 0, "main") . pe_set_u32(syms, 8, 0) . pe_set_u32(syms, 12, 1) .
    pe_set_u64(syms, 32, "bss_slot") . pe_set_u32(syms, 40, 0) . pe_set_u32(syms, 44, 0) .
    int64 rels = VirtualAlloc(0, 64, 12288, 4) .
    pe_set_u32(rels, 0, 2) . pe_set_u32(rels, 4, 1) . pe_set_u32(rels, 8, 4) .
    coff_write_obj_ex(sd, syms, 2, rels, 1, "tmp_m96_test/ob_main.obj") .

    array<text> objs = ["tmp_m96_test/ob_bss.obj", "tmp_m96_test/ob_main.obj"] .
    int64 rc = coff_link_objects_to_pe(objs, "tmp_m96_test/bss_linked.exe") .
    when rc == 0 { yield 0 . }
    yield 1 .
}
'@
    $bssPath = Join-Path $compDir 'tmp_m96_bss.ydv'
    $bssExe  = Join-Path $workDir 't_bss.exe'
    [System.IO.File]::WriteAllText($bssPath, $bssSrc, $utf8NoBom)
    & $compiler $bssPath -o $bssExe | Out-Null
    $bb = $LASTEXITCODE; $br = -1; $bssOutExit = -1
    if ($bb -eq 0) { & $bssExe; $br = $LASTEXITCODE }
    if ($br -eq 0) { & (Join-Path $workDir 'bss_linked.exe'); $bssOutExit = $LASTEXITCODE }
    Assert-Cond ($bb -eq 0 -and $br -eq 0 -and $bssOutExit -eq 77) `
        "Multi-object COFF linker .bss section merging & zero-init" "b=$bb r=$br linked_exit=$bssOutExit"
}
finally {
    Remove-Item (Join-Path $compDir 'tmp_m96_*.ydv') -Force -ErrorAction SilentlyContinue
    if (Test-Path $workDir) { Remove-Item -Recurse -Force $workDir -ErrorAction SilentlyContinue }
}

Write-Host "M96_UNIFIED_SUMMARY passed=$passed failed=$failed"
if ($failed -gt 0) { exit 1 } else { exit 0 }
