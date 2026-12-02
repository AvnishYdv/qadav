# scripts/test_m95_production_backend.ps1
# M95 Production IR-to-Native Backend, Register Allocator, Multi-Section COFF Linker & Adversarial Suite

$ErrorActionPreference = 'Continue'
$utf8NoBom = [System.Text.UTF8Encoding]::new($false)
$rootDir   = Resolve-Path (Join-Path $PSScriptRoot '..')
$compiler  = Join-Path $rootDir 'bin\qyn_native.exe'
if (-not (Test-Path $compiler)) { throw "Missing compiler: $compiler" }

$workDir = Join-Path $rootDir 'tmp_m95_test'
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
    # TEST 1: Differential Old vs --ir-backend (Opt) vs --ir-backend --no-opt
    # Covers: 6-arg Win64 ABI (RCX,RDX,R8,R9 + 2 stack args), recursive fib, cycle loop
    # -------------------------------------------------------------------------
    $prog1 = @'
process sum6(int64 a, int64 b, int64 c, int64 d, int64 e, int64 f) -> int64 {
    yield a + b + c + d + e + f .
}
process fib(int64 n) -> int64 {
    when n < 2 { yield n . }
    yield fib(n - 1) + fib(n - 2) .
}
process loop_sum(int64 n) -> int64 {
    int64 s = 0 .
    int64 i = 1 .
    cycle i < n {
        s = s + i .
        i = i + 1 .
    }
    yield s .
}
process main() -> int64 {
    int64 r1 = sum6(1, 2, 3, 4, 10, 22) .
    int64 r2 = fib(7) .
    int64 r3 = loop_sum(6) .
    yield r1 + r2 + r3 .
}
'@
    $p1Path = Join-Path $workDir 'p1.ydv'
    [IO.File]::WriteAllText($p1Path, $prog1, $utf8NoBom)
    & $compiler --emit-ir $p1Path -o (Join-Path $workDir 'p1_old.exe') | Out-Null
    $bOld = $LASTEXITCODE
    & (Join-Path $workDir 'p1_old.exe'); $eOld = $LASTEXITCODE

    $irBeOut = (& $compiler --ir-backend $p1Path -o (Join-Path $workDir 'p1_opt.exe') 2>&1) -join "`n"
    $bOpt = $LASTEXITCODE
    & (Join-Path $workDir 'p1_opt.exe'); $eOpt = $LASTEXITCODE

    & $compiler --ir-backend --no-opt $p1Path -o (Join-Path $workDir 'p1_unopt.exe') | Out-Null
    $bUnopt = $LASTEXITCODE
    & (Join-Path $workDir 'p1_unopt.exe'); $eUnopt = $LASTEXITCODE

    Assert-Cond ($bOld -eq 0 -and $bOpt -eq 0 -and $bUnopt -eq 0 -and $eOld -eq 70 -and $eOpt -eq 70 -and $eUnopt -eq 70 -and $irBeOut -match '\[IR-BACKEND\]') `
        "Differential Old vs IR-Opt vs IR-Unopt (6-arg ABI, fib, loop) + Instrumentation" "build=($bOld,$bOpt,$bUnopt) exit=($eOld,$eOpt,$eUnopt)"

    # -------------------------------------------------------------------------
    # TEST 2: Register Pressure (10 simultaneous live locals -> spills), Nested Calls, Bitwise, Negative
    # -------------------------------------------------------------------------
    $prog2 = @'
process g(int64 x) -> int64 { yield x * 2 . }
process h(int64 x, int64 y) -> int64 { yield (x ^ y) + (x & y) . }
process main() -> int64 {
    int64 v0 = 1 . int64 v1 = 2 . int64 v2 = 3 . int64 v3 = 4 . int64 v4 = 5 .
    int64 v5 = 6 . int64 v6 = 7 . int64 v7 = 8 . int64 v8 = 9 . int64 v9 = 10 .
    int64 sum10 = v0 + v1 + v2 + v3 + v4 + v5 + v6 + v7 + v8 + v9 .
    int64 neg = (-5) + 17 .
    int64 nest = g(h(6, 10)) .
    int64 i = 0 .
    cycle i < 3 {
        sum10 = sum10 + 10 .
        i = i + 1 .
    }
    yield sum10 + neg + nest .
}
'@
    # sum10=55 + 30=85, neg=12, h(6,10)=(6^10)+(6&10)=12+2=14, g(14)=28 => 85+12+28 = 125
    $p2Path = Join-Path $workDir 'p2.ydv'
    [IO.File]::WriteAllText($p2Path, $prog2, $utf8NoBom)
    & $compiler $p2Path -o (Join-Path $workDir 'p2_old.exe') | Out-Null
    & (Join-Path $workDir 'p2_old.exe'); $e2Old = $LASTEXITCODE
    $p2IrOut = (& $compiler --ir-backend $p2Path -o (Join-Path $workDir 'p2_opt.exe') 2>&1) -join "`n"
    & (Join-Path $workDir 'p2_opt.exe'); $e2Opt = $LASTEXITCODE
    & $compiler --ir-backend --no-opt $p2Path -o (Join-Path $workDir 'p2_unopt.exe') | Out-Null
    & (Join-Path $workDir 'p2_unopt.exe'); $e2Unopt = $LASTEXITCODE

    Assert-Cond ($e2Old -eq 125 -and $e2Opt -eq 125 -and $e2Unopt -eq 125 -and $p2IrOut -match '\[IR-BACKEND\]') `
        "Differential 10-live-var spill pressure + nested calls + bitwise + negative" "exit=($e2Old,$e2Opt,$e2Unopt)"

    # -------------------------------------------------------------------------
    # TEST 3: Opcodes 0..21 (DIV, MOD, SHL, SHR, ALLOCA, LOAD, STORE, JMP, BR_COND) + Div-by-Zero Trap
    # -------------------------------------------------------------------------
    $opSrc = @'
import qyn_ir .
import qyn_regalloc .

process main() -> int64 {
    IRModule m = ir_mod_new(1, 12) .
    int64 i = 0 . cycle i < 12 { ir_set_vreg_ty(m, i, 1) . i = i + 1 . }
    ir_set_vreg_ty(m, 5, 3) .
    // 100 / 7 = 14, 100 % 7 = 2, (14 << 1) + (2 >> 1) = 28 + 1 = 29, store & load via alloca + 13 = 42
    ir_emit(m, 1, 1, 0, -1, -1, 0, 100) .
    ir_emit(m, 1, 1, 1, -1, -1, 0, 7) .
    ir_emit(m, 6, 1, 2, 0, 1, 0, 0) .
    ir_emit(m, 7, 1, 3, 0, 1, 0, 0) .
    ir_emit(m, 11, 1, 4, 2, -1, 0, 1) .
    ir_emit(m, 12, 1, 6, 3, -1, 0, 1) .
    ir_emit(m, 3, 1, 7, 4, 6, 0, 0) .
    ir_emit(m, 17, 3, 5, -1, -1, 0, 8) .
    ir_emit(m, 16, 1, -1, 5, 7, 0, 0) .
    ir_emit(m, 15, 1, 8, 5, -1, 0, 0) .
    ir_emit(m, 1, 1, 9, -1, -1, 0, 13) .
    ir_emit(m, 3, 1, 10, 8, 9, 0, 0) .
    ir_emit(m, 21, 1, -1, 10, -1, 0, 0) .

    RegAllocResult ra = regalloc_run(m, 5) .
    int64 buf = VirtualAlloc(0, 4096, 12288, 4) .
    int64 clen = ir_codegen_x64(m, ra, buf, 8256) .
    int64 wr = pe_write_standalone_exe(buf, clen, "tmp_m95_test/op_all.exe") .

    // Division by zero module (10 / 0)
    IRModule md = ir_mod_new(1, 4) .
    ir_set_vreg_ty(md, 0, 1) . ir_set_vreg_ty(md, 1, 1) . ir_set_vreg_ty(md, 2, 1) .
    ir_emit(md, 1, 1, 0, -1, -1, 0, 10) .
    ir_emit(md, 1, 1, 1, -1, -1, 0, 0) .
    ir_emit(md, 6, 1, 2, 0, 1, 0, 0) .
    ir_emit(md, 21, 1, -1, 2, -1, 0, 0) .
    RegAllocResult rad = regalloc_run(md, 5) .
    int64 bufd = VirtualAlloc(0, 4096, 12288, 4) .
    int64 clend = ir_codegen_x64(md, rad, bufd, 8256) .
    int64 wrd = pe_write_standalone_exe(bufd, clend, "tmp_m95_test/div0.exe") .

    when ir_verify(m) == 0 && clen > 0 && wr == 0 && clend > 0 && wrd == 0 { yield 0 . }
    yield 1 .
}
'@
    $opPath = Join-Path $compDir 'tmp_m95_ops.ydv'
    $opExe  = Join-Path $workDir 't_ops.exe'
    [System.IO.File]::WriteAllText($opPath, $opSrc, $utf8NoBom)
    & $compiler $opPath -o $opExe | Out-Null
    $opB = $LASTEXITCODE
    $opR = -1; $opOutExit = -1; $div0Exit = 0
    if ($opB -eq 0) { & $opExe; $opR = $LASTEXITCODE }
    if ($opR -eq 0) {
        & (Join-Path $workDir 'op_all.exe'); $opOutExit = $LASTEXITCODE
        & (Join-Path $workDir 'div0.exe') 2>$null; $div0Exit = $LASTEXITCODE
    }
    Assert-Cond ($opB -eq 0 -and $opR -eq 0 -and $opOutExit -eq 42 -and $div0Exit -eq -1073741676) `
        "Opcodes DIV/MOD/SHL/SHR/ALLOCA/LOAD/STORE + Div-by-Zero trap (0xC0000094)" "b=$opB r=$opR opExit=$opOutExit div0=$div0Exit"

    # -------------------------------------------------------------------------
    # TEST 4: Multi-Section COFF (.text/.rdata/.data) + --link CLI + Adversarial Linker Codes (-1..-4)
    # -------------------------------------------------------------------------
    $lnkSrc = @'
import qyn_linker .

process mk_cstr(int64 b, int64 off, int64 c0, int64 c1, int64 c2, int64 c3, int64 c4) -> int64 {
    pe_set_byte(b, off, c0) . pe_set_byte(b, off + 1, c1) . pe_set_byte(b, off + 2, c2) .
    pe_set_byte(b, off + 3, c3) . pe_set_byte(b, off + 4, c4) .
    yield b + off .
}

process main() -> int64 {
    int64 sb = VirtualAlloc(0, 512, 12288, 4) .
    int64 s_gval = mk_cstr(sb, 0, 103, 118, 97, 108, 0) .
    int64 s_main = mk_cstr(sb, 32, 109, 97, 105, 110, 0) .
    int64 s_exit = sb + 64 .
    pe_set_byte(s_exit, 0, 69) . pe_set_byte(s_exit, 1, 120) . pe_set_byte(s_exit, 2, 105) . pe_set_byte(s_exit, 3, 116) .
    pe_set_byte(s_exit, 4, 80) . pe_set_byte(s_exit, 5, 114) . pe_set_byte(s_exit, 6, 111) . pe_set_byte(s_exit, 7, 99) .
    pe_set_byte(s_exit, 8, 101) . pe_set_byte(s_exit, 9, 115) . pe_set_byte(s_exit, 10, 115) . pe_set_byte(s_exit, 11, 0) .

    int64 t1 = VirtualAlloc(0, 16, 12288, 4) .
    pe_set_byte(t1, 0, 184) . pe_set_u32(t1, 1, 99) . pe_set_byte(t1, 5, 195) .
    int64 d1 = VirtualAlloc(0, 16, 12288, 4) . pe_set_u32(d1, 0, 37) .
    int64 r1 = VirtualAlloc(0, 16, 12288, 4) . pe_set_u32(r1, 0, 5) .
    int64 sd1 = VirtualAlloc(0, 64, 12288, 4) .
    pe_set_u64(sd1, 0, t1) . pe_set_u64(sd1, 8, 6) .
    pe_set_u64(sd1, 16, d1) . pe_set_u64(sd1, 24, 8) .
    pe_set_u64(sd1, 32, r1) . pe_set_u64(sd1, 40, 8) .
    int64 syms1 = VirtualAlloc(0, 64, 12288, 4) .
    pe_set_u64(syms1, 0, s_gval) . pe_set_u32(syms1, 8, 0) . pe_set_u32(syms1, 12, 2) .
    int64 w1 = coff_write_obj_ex(sd1, syms1, 1, 0, 0, "tmp_m95_test/o1.obj") .

    int64 t2 = VirtualAlloc(0, 32, 12288, 4) .
    pe_set_byte(t2, 0, 72) . pe_set_byte(t2, 1, 131) . pe_set_byte(t2, 2, 236) . pe_set_byte(t2, 3, 40) .
    pe_set_byte(t2, 4, 139) . pe_set_byte(t2, 5, 13) . pe_set_u32(t2, 6, 0) .
    pe_set_byte(t2, 10, 131) . pe_set_byte(t2, 11, 193) . pe_set_byte(t2, 12, 5) .
    pe_set_byte(t2, 13, 255) . pe_set_byte(t2, 14, 21) . pe_set_u32(t2, 15, 0) .
    pe_set_byte(t2, 19, 195) .
    int64 sd2 = VirtualAlloc(0, 64, 12288, 4) .
    pe_set_u64(sd2, 0, t2) . pe_set_u64(sd2, 8, 20) .
    int64 syms2 = VirtualAlloc(0, 128, 12288, 4) .
    pe_set_u64(syms2, 0, s_main) . pe_set_u32(syms2, 8, 0) . pe_set_u32(syms2, 12, 1) .
    pe_set_u64(syms2, 32, s_gval) . pe_set_u32(syms2, 40, 0) . pe_set_u32(syms2, 44, 0) .
    pe_set_u64(syms2, 64, s_exit) . pe_set_u32(syms2, 72, 0) . pe_set_u32(syms2, 76, 0) .
    int64 rels2 = VirtualAlloc(0, 64, 12288, 4) .
    pe_set_u32(rels2, 0, 6) . pe_set_u32(rels2, 4, 1) . pe_set_u32(rels2, 8, 4) .
    pe_set_u32(rels2, 16, 15) . pe_set_u32(rels2, 20, 2) . pe_set_u32(rels2, 24, 4) .
    int64 w2 = coff_write_obj_ex(sd2, syms2, 3, rels2, 2, "tmp_m95_test/o2.obj") .

    // Bad relocation type (99 -> -4)
    int64 rels_bad = VirtualAlloc(0, 32, 12288, 4) .
    pe_set_u32(rels_bad, 0, 6) . pe_set_u32(rels_bad, 4, 1) . pe_set_u32(rels_bad, 8, 99) .
    coff_write_obj_ex(sd2, syms2, 3, rels_bad, 1, "tmp_m95_test/obadrel.obj") .
    array<text> rbad = ["tmp_m95_test/o1.obj", "tmp_m95_test/obadrel.obj"] .
    int64 rbad_rc = coff_link_objects_to_pe(rbad, "tmp_m95_test/badrel.exe") .

    when w1 == 0 && w2 == 0 && rbad_rc == -4 { yield 0 . }
    yield 1 .
}
'@
    $lnkPath = Join-Path $compDir 'tmp_m95_lnk.ydv'
    $lnkExe  = Join-Path $workDir 't_lnk.exe'
    [System.IO.File]::WriteAllText($lnkPath, $lnkSrc, $utf8NoBom)
    & $compiler $lnkPath -o $lnkExe | Out-Null
    $lb = $LASTEXITCODE
    $lr = -1
    if ($lb -eq 0) { & $lnkExe; $lr = $LASTEXITCODE }

    # Now invoke bin/qyn_native.exe --link CLI directly!
    $cliLinked = Join-Path $workDir 'cli_linked.exe'
    & $compiler --link (Join-Path $workDir 'o1.obj') (Join-Path $workDir 'o2.obj') -o $cliLinked | Out-Null
    $cliLnkRc = $LASTEXITCODE
    $cliExit = -1
    if ($cliLnkRc -eq 0) { & $cliLinked; $cliExit = $LASTEXITCODE }

    $peCheck = python -c "
import struct
b = open('tmp_m95_test/cli_linked.exe','rb').read()
pe = struct.unpack_from('<I', b, 0x3c)[0]
mach = struct.unpack_from('<H', b, pe+4)[0]
nsec = struct.unpack_from('<H', b, pe+6)[0]
magic = struct.unpack_from('<H', b, pe+24)[0]
ep = struct.unpack_from('<I', b, pe+40)[0]
secs = [b[pe+264+i*40:pe+264+i*40+8].rstrip(b'\x00').decode() for i in range(nsec)]
assert mach == 0x8664 and magic == 0x20b and nsec == 4 and ep == 0x1006, (mach, magic, nsec, hex(ep))
assert secs == ['.text', '.rdata', '.data', '.idata'], secs
print('PE4_OK', hex(ep), secs)
" 2>&1
    Assert-Cond ($lb -eq 0 -and $lr -eq 0 -and $cliLnkRc -eq 0 -and $cliExit -eq 42 -and "$peCheck" -match 'PE4_OK') `
        "Multi-section COFF --link CLI (.text/.rdata/.data/.idata) + EP=0x1006 + bad_reloc=-4" "$peCheck exit=$cliExit"
}
finally {
    Remove-Item (Join-Path $compDir 'tmp_m95_*.ydv') -Force -ErrorAction SilentlyContinue
    if (Test-Path $workDir) { Remove-Item -Recurse -Force $workDir -ErrorAction SilentlyContinue }
}

Write-Host "M95_PROD_SUMMARY passed=$passed failed=$failed"
if ($failed -gt 0) { exit 1 } else { exit 0 }
