# scripts/test_m94_native_backend.ps1
# M94 Native Backend Regression Suite:
# 1. qyn_ir.ydv: IR Verifier (errs 2,3,4,5) + 8-pass Optimizer
# 2. qyn_regalloc.ydv: Physical GPRs, K=3 spilling, unopt vs opt differential PE execution, opcode rejection (-1), PE32+ header check
# 3. qyn_linker.ydv: Multi-object COFF .obj emission & linking (exit=42, dup=-2, undef=-3, bad=-1)
# 4. bin/qyn_native.exe: --incremental cache create/hit/invalidation, --budget, mutable alias code=19

$ErrorActionPreference = 'Continue'
$utf8NoBom = [System.Text.UTF8Encoding]::new($false)
$rootDir  = Resolve-Path (Join-Path $PSScriptRoot '..')
$compiler = Join-Path $rootDir 'bin\qyn_native.exe'
if (-not (Test-Path $compiler)) { throw "Missing compiler: $compiler" }

$workDir = Join-Path $rootDir 'tmp_m94_test'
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
    # TEST 1: qyn_ir.ydv Verifier + Optimizer
    # -------------------------------------------------------------------------
    $irTestSrc = @'
import qyn_ir .

process main() -> int64 {
    IRModule m = ir_mod_new(1, 5) .
    ir_set_vreg_ty(m, 0, 1) .
    ir_set_vreg_ty(m, 1, 1) .
    ir_set_vreg_ty(m, 2, 1) .
    ir_set_vreg_ty(m, 3, 1) .
    ir_emit(m, 1, 1, 0, -1, -1, 0, 20) .
    ir_emit(m, 1, 1, 1, -1, -1, 0, 22) .
    ir_emit(m, 3, 1, 2, 0, 1, 0, 0) .
    ir_emit(m, 1, 1, 3, -1, -1, 0, 999) .
    ir_emit(m, 21, 1, -1, 2, -1, 0, 0) .
    int64 v_ok = ir_verify(m) .
    int64 chg = ir_optimize(m) .
    int64 active_after = ir_count_active(m) .

    IRModule m2 = ir_mod_new(1, 2) .
    ir_set_vreg_ty(m2, 0, 1) .
    ir_emit(m2, 21, 1, -1, 9, -1, 0, 0) .
    int64 e6 = ir_verify(m2) .

    IRModule m3 = ir_mod_new(1, 2) .
    ir_set_vreg_ty(m3, 0, 1) .
    ir_emit(m3, 1, 1, 0, -1, -1, 0, 1) .
    int64 e5 = ir_verify(m3) .

    IRModule m4 = ir_mod_new(1, 2) .
    ir_emit(m4, 19, 0, -1, -1, -1, 0, 99) .
    int64 e3 = ir_verify(m4) .

    IRModule m5 = ir_mod_new(1, 2) .
    ir_set_vreg_ty(m5, 0, 1) .
    ir_set_vreg_ty(m5, 1, 0) .
    ir_emit(m5, 3, 1, 0, 0, 1, 0, 0) .
    ir_emit(m5, 21, 1, -1, 0, -1, 0, 0) .
    int64 e2 = ir_verify(m5) .

    when v_ok == 0 && chg > 0 && active_after > 0 && e2 == 2 && e3 == 3 && e5 == 5 && e6 == 6 {
        yield 0 .
    }
    yield 1 .
}
'@
    $irTestPath = Join-Path $compDir 'tmp_m94_ir.ydv'
    $irExePath  = Join-Path $workDir 't_ir.exe'
    [System.IO.File]::WriteAllText($irTestPath, $irTestSrc, $utf8NoBom)
    & $compiler $irTestPath -o $irExePath 2>$null | Out-Null
    $irBuildRc = $LASTEXITCODE
    $irRunRc = -1
    if ($irBuildRc -eq 0) { & $irExePath; $irRunRc = $LASTEXITCODE }
    Assert-Cond ($irBuildRc -eq 0 -and $irRunRc -eq 0) "qyn_ir verifier (errs 2,3,4,5) & optimizer" "build_rc=$irBuildRc run_rc=$irRunRc"

    # -------------------------------------------------------------------------
    # TEST 2: qyn_regalloc.ydv Physical GPRs + Spilling + Differential Unopt vs Opt + Bad Opcode
    # -------------------------------------------------------------------------
    $raTestSrc = @'
import qyn_ir .
import qyn_regalloc .

process build_expr_mod() -> IRModule {
    IRModule m = ir_mod_new(1, 7) .
    int64 i = 0 .
    cycle i < 7 {
        ir_set_vreg_ty(m, i, 1) .
        i = i + 1 .
    }
    ir_emit(m, 1, 1, 0, -1, -1, 0, 10) .
    ir_emit(m, 1, 1, 1, -1, -1, 0, 20) .
    ir_emit(m, 1, 1, 2, -1, -1, 0, 12) .
    ir_emit(m, 1, 1, 3, -1, -1, 0, 5) .
    ir_emit(m, 3, 1, 4, 0, 1, 0, 0) .
    ir_emit(m, 3, 1, 5, 4, 2, 0, 0) .
    ir_emit(m, 4, 1, 6, 5, 3, 0, 0) .
    ir_emit(m, 3, 1, 6, 6, 3, 0, 0) .
    ir_emit(m, 21, 1, -1, 6, -1, 0, 0) .
    yield m .
}

process main() -> int64 {
    IRModule m1 = build_expr_mod() .
    RegAllocResult ra1 = regalloc_run(m1, 3) .
    int64 buf1 = VirtualAlloc(0, 4096, 12288, 4) .
    int64 len1 = ir_codegen_x64(m1, ra1, buf1, 8256) .
    int64 wr1 = pe_write_standalone_exe(buf1, len1, "tmp_m94_test/ra_unopt.exe") .

    IRModule m2 = build_expr_mod() .
    int64 chg = ir_optimize(m2) .
    RegAllocResult ra2 = regalloc_run(m2, 5) .
    int64 buf2 = VirtualAlloc(0, 4096, 12288, 4) .
    int64 len2 = ir_codegen_x64(m2, ra2, buf2, 8256) .
    int64 wr2 = pe_write_standalone_exe(buf2, len2, "tmp_m94_test/ra_opt.exe") .

    IRModule m_bad = ir_mod_new(1, 1) .
    ir_set_vreg_ty(m_bad, 0, 1) .
    ir_emit(m_bad, 99, 1, 0, -1, -1, 0, 0) .
    RegAllocResult ra_bad = regalloc_run(m_bad, 5) .
    int64 buf_bad = VirtualAlloc(0, 1024, 12288, 4) .
    int64 bad_rc = ir_codegen_x64(m_bad, ra_bad, buf_bad, 0) .

    when ra1.spill_cnt > 0 && len1 > len2 && wr1 == 0 && chg > 0 && ra2.spill_cnt == 0 && wr2 == 0 && bad_rc == -1 {
        yield 0 .
    }
    yield 1 .
}
'@
    $raTestPath = Join-Path $compDir 'tmp_m94_ra.ydv'
    $raExePath  = Join-Path $workDir 't_ra.exe'
    [System.IO.File]::WriteAllText($raTestPath, $raTestSrc, $utf8NoBom)
    & $compiler $raTestPath -o $raExePath 2>$null | Out-Null
    $raBuildRc = $LASTEXITCODE
    $raRunRc = -1
    if ($raBuildRc -eq 0) { & $raExePath; $raRunRc = $LASTEXITCODE }

    $unoptExit = -1
    $optExit   = -1
    if (Test-Path (Join-Path $workDir 'ra_unopt.exe')) {
        & (Join-Path $workDir 'ra_unopt.exe')
        $unoptExit = $LASTEXITCODE
    }
    if (Test-Path (Join-Path $workDir 'ra_opt.exe')) {
        & (Join-Path $workDir 'ra_opt.exe')
        $optExit = $LASTEXITCODE
    }
    Assert-Cond ($raBuildRc -eq 0 -and $raRunRc -eq 0 -and $unoptExit -eq 42 -and $optExit -eq 42) `
        "qyn_regalloc differential PE + spill + bad_rc=-1" "build_rc=$raBuildRc run_rc=$raRunRc unopt=$unoptExit opt=$optExit"

    # Python PE32+ header & callee-saved prologue check
    $pyPeCheck = python -c "
import struct
for p in ['tmp_m94_test/ra_unopt.exe','tmp_m94_test/ra_opt.exe']:
    b = open(p,'rb').read()
    pe = struct.unpack_from('<I', b, 0x3c)[0]
    mach = struct.unpack_from('<H', b, pe+4)[0]
    magic = struct.unpack_from('<H', b, pe+24)[0]
    code = b[512:523].hex()
    assert mach == 0x8664 and magic == 0x20b, (mach, magic)
    assert code == '53565741544155554889e5', code
print('PE_OK', len(b))
" 2>&1
    Assert-Cond ($LASTEXITCODE -eq 0 -and "$pyPeCheck" -match 'PE_OK') "PE32+ header & GPR prologue verification" "$pyPeCheck"

    # -------------------------------------------------------------------------
    # TEST 3: qyn_linker.ydv Multi-Object COFF Linking + Error Rejection
    # -------------------------------------------------------------------------
    $linkTestSrc = @'
import qyn_linker .

process mk_str_main(int64 b) -> int64 {
    pe_set_byte(b, 0, 109) .
    pe_set_byte(b, 1, 97) .
    pe_set_byte(b, 2, 105) .
    pe_set_byte(b, 3, 110) .
    pe_set_byte(b, 4, 0) .
    yield b .
}

process mk_str_add(int64 b) -> int64 {
    pe_set_byte(b, 0, 97) .
    pe_set_byte(b, 1, 100) .
    pe_set_byte(b, 2, 100) .
    pe_set_byte(b, 3, 95) .
    pe_set_byte(b, 4, 118) .
    pe_set_byte(b, 5, 97) .
    pe_set_byte(b, 6, 108) .
    pe_set_byte(b, 7, 115) .
    pe_set_byte(b, 8, 0) .
    yield b .
}

process mk_str_exit(int64 b) -> int64 {
    pe_set_byte(b, 0, 69) . pe_set_byte(b, 1, 120) . pe_set_byte(b, 2, 105) . pe_set_byte(b, 3, 116) .
    pe_set_byte(b, 4, 80) . pe_set_byte(b, 5, 114) . pe_set_byte(b, 6, 111) . pe_set_byte(b, 7, 99) .
    pe_set_byte(b, 8, 101) . pe_set_byte(b, 9, 115) . pe_set_byte(b, 10, 115) . pe_set_byte(b, 11, 0) .
    yield b .
}

process main() -> int64 {
    int64 sbuf = VirtualAlloc(0, 256, 12288, 4) .
    int64 s_main = mk_str_main(sbuf) .
    int64 s_add  = mk_str_add(sbuf + 32) .
    int64 s_exit = mk_str_exit(sbuf + 64) .

    int64 c1 = VirtualAlloc(0, 64, 12288, 4) .
    pe_set_byte(c1, 0, 72) . pe_set_byte(c1, 1, 131) . pe_set_byte(c1, 2, 236) . pe_set_byte(c1, 3, 40) .
    pe_set_byte(c1, 4, 232) . pe_set_byte(c1, 5, 0) . pe_set_byte(c1, 6, 0) . pe_set_byte(c1, 7, 0) . pe_set_byte(c1, 8, 0) .
    pe_set_byte(c1, 9, 72) . pe_set_byte(c1, 10, 137) . pe_set_byte(c1, 11, 193) .
    pe_set_byte(c1, 12, 255) . pe_set_byte(c1, 13, 21) . pe_set_byte(c1, 14, 0) . pe_set_byte(c1, 15, 0) . pe_set_byte(c1, 16, 0) . pe_set_byte(c1, 17, 0) .
    pe_set_byte(c1, 18, 195) .

    int64 syms1 = VirtualAlloc(0, 256, 12288, 4) .
    pe_set_u64(syms1, 0, s_main) . pe_set_u32(syms1, 8, 0) . pe_set_u32(syms1, 12, 1) .
    pe_set_u64(syms1, 32, s_add) . pe_set_u32(syms1, 40, 0) . pe_set_u32(syms1, 44, 0) .
    pe_set_u64(syms1, 64, s_exit) . pe_set_u32(syms1, 72, 0) . pe_set_u32(syms1, 76, 0) .

    int64 rels1 = VirtualAlloc(0, 64, 12288, 4) .
    pe_set_u32(rels1, 0, 5) . pe_set_u32(rels1, 4, 1) . pe_set_u32(rels1, 8, 4) .
    pe_set_u32(rels1, 16, 14) . pe_set_u32(rels1, 20, 2) . pe_set_u32(rels1, 24, 4) .

    int64 w1 = coff_write_obj(c1, 19, syms1, 3, rels1, 2, "tmp_m94_test/obj1.obj") .

    int64 c2 = VirtualAlloc(0, 32, 12288, 4) .
    pe_set_byte(c2, 0, 184) . pe_set_byte(c2, 1, 42) . pe_set_byte(c2, 2, 0) . pe_set_byte(c2, 3, 0) . pe_set_byte(c2, 4, 0) . pe_set_byte(c2, 5, 195) .

    int64 syms2 = VirtualAlloc(0, 128, 12288, 4) .
    pe_set_u64(syms2, 0, s_add) . pe_set_u32(syms2, 8, 0) . pe_set_u32(syms2, 12, 1) .
    int64 w2 = coff_write_obj(c2, 6, syms2, 1, 0, 0, "tmp_m94_test/obj2.obj") .

    array<text> objs = ["tmp_m94_test/obj1.obj", "tmp_m94_test/obj2.obj"] .
    int64 lrc = coff_link_objects_to_pe(objs, "tmp_m94_test/linked.exe") .

    array<text> dup_objs = ["tmp_m94_test/obj2.obj", "tmp_m94_test/obj2.obj"] .
    int64 dup_rc = coff_link_objects_to_pe(dup_objs, "tmp_m94_test/dup.exe") .

    array<text> undef_objs = ["tmp_m94_test/obj1.obj"] .
    int64 undef_rc = coff_link_objects_to_pe(undef_objs, "tmp_m94_test/undef.exe") .

    array<text> bad_objs = ["tmp_m94_test/nonexistent.obj"] .
    int64 bad_rc = coff_link_objects_to_pe(bad_objs, "tmp_m94_test/bad.exe") .

    when w1 == 0 && w2 == 0 && lrc == 0 && dup_rc == -2 && undef_rc == -3 && bad_rc == -1 {
        yield 0 .
    }
    yield 1 .
}
'@
    $linkTestPath = Join-Path $compDir 'tmp_m94_link.ydv'
    $linkExePath  = Join-Path $workDir 't_link.exe'
    [System.IO.File]::WriteAllText($linkTestPath, $linkTestSrc, $utf8NoBom)
    & $compiler $linkTestPath -o $linkExePath 2>$null | Out-Null
    $linkBuildRc = $LASTEXITCODE
    $linkRunRc = -1
    if ($linkBuildRc -eq 0) { & $linkExePath; $linkRunRc = $LASTEXITCODE }

    $linkedExit = -1
    if (Test-Path (Join-Path $workDir 'linked.exe')) {
        & (Join-Path $workDir 'linked.exe')
        $linkedExit = $LASTEXITCODE
    }
    Assert-Cond ($linkBuildRc -eq 0 -and $linkRunRc -eq 0 -and $linkedExit -eq 42) `
        "qyn_linker multi-object COFF link & error codes" "build_rc=$linkBuildRc run_rc=$linkRunRc linkedExit=$linkedExit"

    # -------------------------------------------------------------------------
    # TEST 4: CLI --incremental, --budget, cache hit/invalidation, mutable alias code=19
    # -------------------------------------------------------------------------
    $incSrc1 = @'
process main() -> int64 {
    yield 17 .
}
'@
    $incPath  = Join-Path $workDir 't_inc.ydv'
    $incExe   = Join-Path $workDir 't_inc.exe'
    $incCache = "$incExe.qcache"
    [System.IO.File]::WriteAllText($incPath, $incSrc1, $utf8NoBom)

    $budgetOut = (& $compiler --incremental --budget $incPath -o $incExe 2>&1) -join "`n"
    $b1 = $LASTEXITCODE
    $cacheExists = Test-Path $incCache
    $r1 = -1
    if (Test-Path $incExe) { & $incExe; $r1 = $LASTEXITCODE }

    # Cache hit
    & $compiler --incremental $incPath -o $incExe 2>$null | Out-Null
    $b2 = $LASTEXITCODE
    $r2 = -1
    if (Test-Path $incExe) { & $incExe; $r2 = $LASTEXITCODE }

    # Modify source -> cache invalidation & recompile
    $incSrc2 = @'
process main() -> int64 {
    yield 29 .
}
'@
    [System.IO.File]::WriteAllText($incPath, $incSrc2, $utf8NoBom)
    & $compiler --incremental $incPath -o $incExe 2>$null | Out-Null
    $b3 = $LASTEXITCODE
    $r3 = -1
    if (Test-Path $incExe) { & $incExe; $r3 = $LASTEXITCODE }

    Assert-Cond ($b1 -eq 0 -and $cacheExists -and $budgetOut -match 'BUDGET' -and $r1 -eq 17 -and $b2 -eq 0 -and $r2 -eq 17 -and $b3 -eq 0 -and $r3 -eq 29) `
        "--incremental cache create/hit/invalidation + --budget" "b=($b1,$b2,$b3) cache=$cacheExists r=($r1,$r2,$r3)"

    # Mutable alias violation check (code=19)
    $borrowSrc = @'
process touch(array<int64> a, array<int64> b) -> int64 {
    yield 0 .
}
process main() -> int64 {
    array<int64> xs = [1, 2] .
    yield touch(xs, xs) .
}
'@
    $borrowPath = Join-Path $workDir 't_borrow.ydv'
    $borrowExe  = Join-Path $workDir 't_borrow.exe'
    [System.IO.File]::WriteAllText($borrowPath, $borrowSrc, $utf8NoBom)
    $borrowOut = (& $compiler $borrowPath -o $borrowExe 2>&1) -join "`n"
    $borrowRc = $LASTEXITCODE
    Assert-Cond ($borrowRc -eq 19) "mutable alias enforcement (code=19)" "rc=$borrowRc"
}
finally {
    Remove-Item (Join-Path $compDir 'tmp_m94_*.ydv') -Force -ErrorAction SilentlyContinue
    if (Test-Path $workDir) {
        Remove-Item -Recurse -Force $workDir -ErrorAction SilentlyContinue
    }
}

Write-Host "M94_BACKEND_SUMMARY passed=$passed failed=$failed"
if ($failed -gt 0) { exit 1 } else { exit 0 }
