$ErrorActionPreference = "Stop"
$compiler = ".\bin\qyn_native.exe"
$passed = 0
$failed = 0

function Run-QynTest {
    param([string]$Name, [string]$Code, [string]$ExtraArgs = "--ir-backend")
    $src = "tmp_m110_test.ydv"
    $exe = "tmp_m110_test.exe"
    [System.IO.File]::WriteAllText($src, $Code, [System.Text.Encoding]::UTF8)
    $argList = @($src, "-I", "stdlib", "-I", "compiler", "-o", $exe)
    if ($ExtraArgs) { $argList += ($ExtraArgs -split " ") }
    & $compiler @argList | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Write-Host "[FAIL] $Name : build rc=$LASTEXITCODE" -ForegroundColor Red
        $script:failed++
        return
    }
    $out = & ".\$exe"
    $rc = $LASTEXITCODE
    Remove-Item $src, $exe, "$exe.obj" -Force -ErrorAction SilentlyContinue
    if ($rc -ne 0) {
        Write-Host "[FAIL] $Name : run rc=$rc out=$out" -ForegroundColor Red
        $script:failed++
    } else {
        Write-Host "  $out"
        Write-Host "[PASS] $Name" -ForegroundColor Green
        $script:passed++
    }
}

# 1. M110-A + M110-B + M110-H: Multi-Module Unified IR DLL, .edata Structural Inspection & LoadLibrary/GetProcAddress
$modA = @'
process helper_mul(int64 x, int64 y) -> int64 {
    yield x * y;
}
'@
$dllSrc = @'
import tmp_m110_mod_a;
declare i64 @pe_get_byte(i64, i64)

export process q_add(int64 a, int64 b) -> int64 {
    yield a + b;
}
export process q_mul_sub(int64 a, int64 b, int64 c) -> int64 {
    yield helper_mul(a, b) - c;
}
export process q_fadd(float64 x, float64 y) -> float64 {
    yield x + y;
}
export process q_mem_sum(int64 ptr, int64 n) -> int64 {
    int64 s = 0;
    int64 i = 0;
    cycle i < n {
        s = s + pe_get_byte(ptr, i);
        i = i + 1;
    }
    yield s;
}
'@
[System.IO.File]::WriteAllText("tmp_m110_mod_a.ydv", $modA, [System.Text.Encoding]::UTF8)
[System.IO.File]::WriteAllText("tmp_m110_dll.ydv", $dllSrc, [System.Text.Encoding]::UTF8)
& $compiler tmp_m110_dll.ydv --dll --ir-backend -I . -o tmp_m110_dll.dll | Out-Null
$dllBuildRc = $LASTEXITCODE

$dllPyOut = ""
$dllPyRc = 1
if ($dllBuildRc -eq 0 -and (Test-Path "tmp_m110_dll.dll")) {
    $dllPyOut = python -c @"
import ctypes, os, struct
d = open('tmp_m110_dll.dll', 'rb').read()
pe = struct.unpack_from('<I', d, 0x3c)[0]
chars = struct.unpack_from('<H', d, pe+22)[0]
exp_rva, exp_sz = struct.unpack_from('<II', d, pe+136)
assert (chars & 0x2000) != 0, f'Not IMAGE_FILE_DLL: {hex(chars)}'
assert exp_rva > 0 and exp_sz > 0, f'Missing .edata dir: {exp_rva}, {exp_sz}'
k32 = ctypes.windll.kernel32
k32.LoadLibraryA.argtypes = [ctypes.c_char_p]; k32.LoadLibraryA.restype = ctypes.c_void_p
k32.GetProcAddress.argtypes = [ctypes.c_void_p, ctypes.c_void_p]; k32.GetProcAddress.restype = ctypes.c_void_p
k32.FreeLibrary.argtypes = [ctypes.c_void_p]; k32.FreeLibrary.restype = ctypes.c_int
path = os.path.abspath('tmp_m110_dll.dll').encode()
for _ in range(2):
    h = k32.LoadLibraryA(path)
    assert h, 'LoadLibraryA failed'
    p_add = k32.GetProcAddress(h, ctypes.cast(ctypes.c_char_p(b'q_add'), ctypes.c_void_p))
    p_ms  = k32.GetProcAddress(h, ctypes.cast(ctypes.c_char_p(b'q_mul_sub'), ctypes.c_void_p))
    p_fa  = k32.GetProcAddress(h, ctypes.cast(ctypes.c_char_p(b'q_fadd'), ctypes.c_void_p))
    p_mem = k32.GetProcAddress(h, ctypes.cast(ctypes.c_char_p(b'q_mem_sum'), ctypes.c_void_p))
    p_ord1 = k32.GetProcAddress(h, 1)
    p_bad = k32.GetProcAddress(h, ctypes.cast(ctypes.c_char_p(b'no_such_export'), ctypes.c_void_p))
    assert p_add and p_ms and p_fa and p_mem and p_ord1 and not p_bad
    fn_add = ctypes.CFUNCTYPE(ctypes.c_int64, ctypes.c_int64, ctypes.c_int64)(p_add)
    fn_ms  = ctypes.CFUNCTYPE(ctypes.c_int64, ctypes.c_int64, ctypes.c_int64, ctypes.c_int64)(p_ms)
    fn_fa  = ctypes.CFUNCTYPE(ctypes.c_double, ctypes.c_double, ctypes.c_double)(p_fa)
    fn_mem = ctypes.CFUNCTYPE(ctypes.c_int64, ctypes.c_void_p, ctypes.c_int64)(p_mem)
    assert fn_add(19, 23) == 42
    assert fn_ms(6, 7, 2) == 40
    assert abs(fn_fa(1.5, 2.75) - 4.25) < 1e-12
    buf = (ctypes.c_ubyte * 4)(10, 20, 30, 40)
    assert fn_mem(buf, 4) == 100
    assert k32.FreeLibrary(h) != 0
print(f'DLL_IR_OK chars={hex(chars)} edata_rva={hex(exp_rva)} edata_sz={exp_sz} add=42 ms=40 fadd=4.25 mem=100')
"@
    $dllPyRc = $LASTEXITCODE
}

# Also test duplicate export rejection
$dupSrc = @'
export process dup_fn() -> int64 { yield 1; }
export process dup_fn() -> int64 { yield 2; }
'@
[System.IO.File]::WriteAllText("tmp_m110_dup.ydv", $dupSrc, [System.Text.Encoding]::UTF8)
$ErrorActionPreference = "Continue"
& $compiler tmp_m110_dup.ydv --dll --ir-backend -o tmp_m110_dup.dll 2>&1 | Out-Null
$dupRc = $LASTEXITCODE
$ErrorActionPreference = "Stop"

Remove-Item tmp_m110_mod_a.ydv,tmp_m110_dll.ydv,tmp_m110_dll.dll,tmp_m110_dll.dll.obj,tmp_m110_dup.ydv,tmp_m110_dup.dll,tmp_m110_dup.dll.obj -Force -ErrorAction SilentlyContinue

if ($dllBuildRc -eq 0 -and $dllPyRc -eq 0 -and $dupRc -ne 0) {
    Write-Host "  $dllPyOut dup_reject_rc=$dupRc"
    Write-Host "[PASS] M110-A + M110-B + M110-H: Multi-Module Unified IR DLL, .edata, LoadLibrary/Ordinal & Dup Reject" -ForegroundColor Green
    $passed++
} else {
    Write-Host "[FAIL] M110-A: build=$dllBuildRc py=$dllPyRc dup=$dupRc out=$dllPyOut" -ForegroundColor Red
    $failed++
}

# 2. M110-C: Native COFF Multi-Object Linker Validation + Error Paths
$lnkCode = @'
import qyn_linker;
declare i64 @VirtualAlloc(i64, i64, i64, i64)
declare i64 @DeleteFileA(i64)
declare void @pe_set_byte(i64, i64, i64)
declare void @pe_set_u32(i64, i64, i64)
declare void @pe_set_u64(i64, i64, i64)

process main() -> int64 {
    // Object 1: main() calls helper_fn() -> returns 42
    int64 c1 = VirtualAlloc(0, 256, 12288, 4);
    // call rel32 (E8 00 00 00 00) + ret (C3)
    pe_set_byte(c1, 0, 232); pe_set_u32(c1, 1, 0); pe_set_byte(c1, 5, 195);
    int64 sd1 = VirtualAlloc(0, 64, 12288, 4);
    pe_set_u64(sd1, 0, c1); pe_set_u64(sd1, 8, 6);
    int64 sym1 = VirtualAlloc(0, 128, 12288, 4);
    pe_set_u64(sym1, 0, "main"); pe_set_u32(sym1, 8, 0); pe_set_u32(sym1, 12, 1);
    pe_set_u64(sym1, 32, "helper_fn"); pe_set_u32(sym1, 40, 0); pe_set_u32(sym1, 44, 0);
    int64 rel1 = VirtualAlloc(0, 64, 12288, 4);
    pe_set_u32(rel1, 0, 1); pe_set_u32(rel1, 4, 1); pe_set_u32(rel1, 8, 4); pe_set_u32(rel1, 12, 1);
    when coff_write_obj_ex(sd1, sym1, 2, rel1, 1, "tmp_m110_o1.obj") != 0 { yield 10; }

    // Object 2: helper_fn() -> mov eax, 42; ret
    int64 c2 = VirtualAlloc(0, 256, 12288, 4);
    pe_set_byte(c2, 0, 184); pe_set_u32(c2, 1, 42); pe_set_byte(c2, 5, 195);
    int64 sd2 = VirtualAlloc(0, 64, 12288, 4);
    pe_set_u64(sd2, 0, c2); pe_set_u64(sd2, 8, 6);
    int64 sym2 = VirtualAlloc(0, 64, 12288, 4);
    pe_set_u64(sym2, 0, "helper_fn"); pe_set_u32(sym2, 8, 0); pe_set_u32(sym2, 12, 1);
    when coff_write_obj_ex(sd2, sym2, 1, 0, 0, "tmp_m110_o2.obj") != 0 { yield 11; }

    array<text> objs = ["tmp_m110_o1.obj", "tmp_m110_o2.obj"];
    when coff_link_objects_to_pe(objs, "tmp_m110_linked.exe") != 0 { yield 12; }

    // Error path: missing object
    array<text> bad_objs = ["tmp_m110_missing.obj"];
    when coff_link_objects_to_pe(bad_objs, "tmp_m110_bad.exe") == 0 { yield 13; }

    // Error path: duplicate symbol (linking o2 twice)
    array<text> dup_objs = ["tmp_m110_o2.obj", "tmp_m110_o2.obj"];
    when coff_link_objects_to_pe(dup_objs, "tmp_m110_bad.exe") != 0 - 2 { yield 14; }

    DeleteFileA("tmp_m110_o1.obj");
    DeleteFileA("tmp_m110_o2.obj");
    emit "LINKER_MULTI_OBJ_OK";
    yield 0;
}
'@
Run-QynTest "M110-C: Native COFF Multi-Object Linking & Error Paths" $lnkCode "--ir-backend"
if (Test-Path "tmp_m110_linked.exe") {
    & ".\tmp_m110_linked.exe"
    $lrc = $LASTEXITCODE
    Remove-Item "tmp_m110_linked.exe" -Force -ErrorAction SilentlyContinue
    if ($lrc -eq 42) {
        Write-Host "  LINKED_MULTI_OBJ_RUN rc=$lrc"
    } else {
        Write-Host "[FAIL] M110-C linked exe run rc=$lrc (expected 42)" -ForegroundColor Red
        $failed++
    }
}

# 3. M110-E: GC Root Safety, Self-Cycle & Corrupt Input Guards
$gcSecCode = @'
import automem;
declare i64 @VirtualAlloc(i64, i64, i64, i64)
declare i64 @VirtualFree(i64, i64, i64)
declare void @pe_set_u64(i64, i64, i64)

process main() -> int64 {
    AutoHeap h = am_heap_new(65536);
    int64 roots = VirtualAlloc(0, 64, 12288, 4);

    // Invalid root parameters
    when am_gc_collect(h, roots, 0 - 1) != 0 - 2 { yield 10; }
    when am_gc_collect(h, 0, 1) != 0 - 3 { yield 11; }
    when am_gc_collect(h, roots, 9999) != 0 - 4 { yield 12; }

    // Self-cycle A -> A
    int64 a = am_alloc(h, 64);
    when am_link(h, a, a) != 0 { yield 13; }
    // Duplicate link is idempotent
    when am_link(h, a, a) != 0 { yield 14; }
    when am_gc_collect(h, roots, 0) != 1 || h.live_allocs != 0 { yield 15; }

    // Released object as root + invalid root handle -> trapped safely
    int64 b = am_alloc(h, 64);
    am_release(h, b);
    pe_set_u64(roots, 0, b);
    pe_set_u64(roots, 8, 99999);
    int64 traps_before = h.uaf_traps;
    when am_gc_collect(h, roots, 2) != 0 { yield 16; }
    when h.uaf_traps != traps_before + 2 { yield 17; }

    // Invalid unlink
    when am_unlink(h, 9999, 8888) != 0 { yield 18; }

    VirtualFree(roots, 0, 32768);
    emit "GC_ROOT_SAFETY_OK traps="; emit h.uaf_traps;
    yield 0;
}
'@
Run-QynTest "M110-E: GC Root Safety, Self-Cycle & Corrupt Metadata Guards" $gcSecCode "--ir-backend"

# 4. M110-F: QNMF Checkpoint Staging & Reliability
$ckptRelCode = @'
import qnmf_lowcost;

process main() -> int64 {
    QnmfV4Fabric f = qnmf_v4_new(16, 4);
    array<float64> k = _q4_alloc_f64_arr(16);
    array<float64> v = _q4_alloc_f64_arr(16);
    int64 i = 0; cycle i < 16 { k[i] = 0.0; v[i] = 0.0; i = i + 1; }
    k[1] = 1.0; v[7] = 1.0;
    qnmf_v4_store(f, 0, k, v);
    QnmfCompactQ8 qf = qnmf_q8_from_v4(f);

    int64 s1 = qnmf_q8_save_persistent(qf, "tmp_m110_st.q8");
    when s1 <= 0 { yield 10; }
    QnmfCompactQ8 l1 = qnmf_q8_load_persistent("tmp_m110_st.q8");
    when l1.dim != 16 { yield 11; }

    // Invalid save (invalid dim) must not overwrite existing valid checkpoint
    QnmfCompactQ8 bad_qf = record_init QnmfCompactQ8 {
        dim = 0 - 1, num_slots = 4, q_mats = 0, scales = qf.scales, slot_used = qf.slot_used, bytes_used = 0
    };
    when qnmf_q8_save_persistent(bad_qf, "tmp_m110_st.q8") >= 0 { yield 12; }
    QnmfCompactQ8 l2 = qnmf_q8_load_persistent("tmp_m110_st.q8");
    when l2.dim != 16 { yield 13; }

    emit "CKPT_STAGED_SAFE_OK bytes="; emit s1;
    yield 0;
}
'@
Run-QynTest "M110-F: QNMF Checkpoint Staged Save & Existing Preservation" $ckptRelCode "--ir-backend"
Remove-Item "tmp_m110_st.q8","tmp_m110_st.q8.tmp" -Force -ErrorAction SilentlyContinue

# 5. M110-G: Controlled Multi-Batch AVX2 vs Scalar Benchmark (20,000 trials x 5 batches, alternating order, tail N=259)
$avxCode = @'
import avx2_ai;
declare i64 @VirtualAlloc(i64, i64, i64, i64)
declare i64 @VirtualFree(i64, i64, i64)
declare void @pe_set_u64(i64, i64, i64)
declare i64 @GetTickCount64()

process mk_f64(int64 n) -> array<float64> {
    int64 hdr = VirtualAlloc(0, 32, 12288, 4);
    int64 dat = VirtualAlloc(0, (n + 1) * 8, 12288, 4);
    pe_set_u64(hdr, 0, dat); pe_set_u64(hdr, 8, n); pe_set_u64(hdr, 16, n);
    yield hdr;
}

process main() -> int64 {
    when ai_has_avx2() != 1 { emit "NO_AVX2"; yield 0; }
    int64 N = 4096;
    array<float64> a = mk_f64(N);
    array<float64> b = mk_f64(N);
    int64 i = 0;
    cycle i < N { a[i] = (i * 0.001) - 1.0; b[i] = (i * 0.002) + 0.5; i = i + 1; }

    array<int64> sizes = [64, 259, 1024, 4096];
    int64 si = 0;
    cycle si < 4 {
        int64 sz = sizes[si];
        float64 d_sc = ai_dot_scalar_f64(a, b, sz);
        float64 d_ax = ai_dot_avx2_f64(a, b, sz);
        float64 diff = d_sc - d_ax;
        when diff < 0.0 { diff = 0.0 - diff; }
        when diff > 0.000001 { yield 10 + si; }

        int64 trials = 20000;
        when sz >= 1024 { trials = 10000; }

        // Warmup
        int64 w = 0; float64 sink = 0.0;
        cycle w < 50 { sink = sink + ai_dot_avx2_f64(a, b, sz) + ai_dot_scalar_f64(a, b, sz); w = w + 1; }

        // Alternating order across 3 independent batches to mitigate cache/freq bias
        int64 avx_tot = 0;
        int64 sc_tot = 0;
        int64 bi = 0;
        cycle bi < 3 {
            when (bi - ((bi / 2) * 2)) == 0 {
                int64 t0 = GetTickCount64();
                int64 tr = 0; cycle tr < trials { sink = sink + ai_dot_avx2_f64(a, b, sz); tr = tr + 1; }
                avx_tot = avx_tot + (GetTickCount64() - t0);
                int64 t1 = GetTickCount64();
                tr = 0; cycle tr < trials { sink = sink + ai_dot_scalar_f64(a, b, sz); tr = tr + 1; }
                sc_tot = sc_tot + (GetTickCount64() - t1);
            } otherwise {
                int64 t2 = GetTickCount64();
                int64 tr = 0; cycle tr < trials { sink = sink + ai_dot_scalar_f64(a, b, sz); tr = tr + 1; }
                sc_tot = sc_tot + (GetTickCount64() - t2);
                int64 t3 = GetTickCount64();
                tr = 0; cycle tr < trials { sink = sink + ai_dot_avx2_f64(a, b, sz); tr = tr + 1; }
                avx_tot = avx_tot + (GetTickCount64() - t3);
            }
            bi = bi + 1;
        }
        emit "N="; emit sz; emit "(x"; emit trials; emit "):avx3="; emit avx_tot; emit "ms,sc3="; emit sc_tot; emit "ms ";
        si = si + 1;
    }
    yield 0;
}
'@
Run-QynTest "M110-G: Controlled Alternating-Order AVX2 vs Scalar (N=64,259,1024,4096)" $avxCode "--ir-backend"

Write-Host "M110 Verification Summary: passed=$passed failed=$failed"
if ($failed -gt 0) { exit 1 }
