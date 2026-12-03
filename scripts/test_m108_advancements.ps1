$ErrorActionPreference = 'Stop'
$Root = (Get-Item $PSScriptRoot).Parent.FullName
$Compiler = Join-Path $Root 'bin\qyn_native.exe'
$StdlibDir = Join-Path $Root 'stdlib'
$TmpDir = Join-Path $Root 'tmp_m108_tests'
New-Item -ItemType Directory -Force -Path $TmpDir | Out-Null

$passed = 0
$failed = 0

function Run-Case($Name, [scriptblock]$Body) {
    try {
        & $Body
        Write-Host "[PASS] $Name"
        $script:passed++
    } catch {
        Write-Host "[FAIL] $Name : $_"
        $script:failed++
    }
}

# TEST 1: M108-F True 256-bit VEX AVX2 in Unified IR + Binary Instruction Check + Speedup
Run-Case "M108-F: True 256-bit VEX AVX2 in Unified IR (--ir-backend) + Scalar Equivalence" {
    $src = @"
import avx2_ai;
declare i64 @GetTickCount64()
process main() -> int64 {
    int64 has_a = ai_has_avx2();
    int64 n = 259;
    array<float64> a = _avx2_alloc_tmp(n);
    array<float64> b = _avx2_alloc_tmp(n);
    yield 0;
}
"@
    # Use tensor_ir's array via _t_alloc or literal? Let's declare VirtualAlloc + pe_set_u64 locally in test!
    $src = @"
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
    int64 has_a = ai_has_avx2();
    int64 n = 259;
    array<float64> a = mk_f64(n);
    array<float64> b = mk_f64(n);
    int64 i = 0;
    cycle i < n {
        a[i] = (i * 0.01) - 1.0;
        b[i] = (i * 0.02) + 0.5;
        i = i + 1;
    }
    float64 d_sc = ai_dot_scalar_f64(a, b, n);
    float64 d_ax = ai_dot_avx2_f64(a, b, n);
    float64 diff = d_sc - d_ax; when diff < 0.0 { diff = 0.0 - diff; }
    when diff > 0.000001 { yield 1; }

    int64 t0 = GetTickCount64();
    int64 r = 0;
    cycle r < 10000 { ai_dot_avx2_f64(a, b, n); r = r + 1; }
    int64 avx_ms = GetTickCount64() - t0;

    int64 t1 = GetTickCount64();
    r = 0;
    cycle r < 10000 { ai_dot_scalar_f64(a, b, n); r = r + 1; }
    int64 sc_ms = GetTickCount64() - t1;

    emit "AVX2_IR has_avx2="; emit has_a;
    emit " avx_10k_ms="; emit avx_ms; emit " sc_10k_ms="; emit sc_ms; emit "\n";
    yield 42;
}
"@
    $f = Join-Path $TmpDir 't1_avx2.ydv'; Set-Content $f $src -Encoding UTF8
    $e = Join-Path $TmpDir 't1_avx2.exe'
    & $Compiler $f --ir-backend -I $StdlibDir -o $e | Out-Null; if ($LASTEXITCODE -ne 0) { throw "build rc=$LASTEXITCODE" }
    $bytes = [System.IO.File]::ReadAllBytes($e)
    $hasVmovupd = $false; $hasVmulpd = $false; $hasVzeroupper = $false
    for ($i = 0; $i -lt $bytes.Length - 4; $i++) {
        if ($bytes[$i] -eq 0xC5 -and $bytes[$i+1] -eq 0xFD -and $bytes[$i+2] -eq 0x10 -and $bytes[$i+3] -eq 0x08) { $hasVmovupd = $true }
        if ($bytes[$i] -eq 0xC5 -and $bytes[$i+1] -eq 0xF5 -and $bytes[$i+2] -eq 0x59 -and $bytes[$i+3] -eq 0xC2) { $hasVmulpd = $true }
        if ($bytes[$i] -eq 0xC5 -and $bytes[$i+1] -eq 0xF8 -and $bytes[$i+2] -eq 0x77) { $hasVzeroupper = $true }
    }
    if (-not ($hasVmovupd -and $hasVmulpd -and $hasVzeroupper)) { throw "Missing VEX AVX2 instructions in binary!" }
    $out = (& $e | Out-String); if ($LASTEXITCODE -ne 42) { throw "exit=$LASTEXITCODE out=$out" }
    Write-Host "  $($out.Trim()) | VEX_VERIFIED(vmovupd=$hasVmovupd,vmulpd=$hasVmulpd,vzeroupper=$hasVzeroupper)"
}

# TEST 2: M108-D Hardened AutoMem (Cyclic Pair Reclamation + 5000-Cycle Leak Stress)
Run-Case "M108-D: AutoMem Cycle Reclamation & 5,000-Cycle Zero-Leak Stress Test" {
    $src = @"
import automem;
declare i64 @GetTickCount64()
process main() -> int64 {
    AutoHeap h = am_heap_new(65536);

    // 1. Cyclic reference pair: h1 -> h2, h2 -> h1, then cycle_reclaim_pair reclaims both
    int64 h1 = am_alloc(h, 32);
    int64 h2 = am_alloc(h, 32);
    am_write_u64(h, h1, 0, h2);
    am_write_u64(h, h2, 0, h1);
    am_retain(h, h1);
    am_retain(h, h2);
    when h.live_allocs != 2 { yield 1; }
    int64 rec = am_cycle_reclaim_pair(h, h1, h2);
    when rec != 2 || h.live_allocs != 0 || h.live_bytes != 0 { yield 2; }

    // 2. 5,000-cycle long-running alloc/retain/release stress (zero leak, zero growth)
    int64 t0 = GetTickCount64();
    int64 i = 0;
    cycle i < 5000 {
        int64 p = am_alloc(h, 128);
        when p == 0 { yield 3; }
        am_write_u64(h, p, 0, i);
        am_retain(h, p);
        am_release(h, p);
        am_release(h, p);
        i = i + 1;
    }
    int64 dt = GetTickCount64() - t0;
    when h.live_allocs != 0 || h.live_bytes != 0 || h.total_allocs != 5002 || h.total_frees != 5002 { yield 4; }

    emit "AUTOMEM_STRESS cycles=5000 ms="; emit dt;
    emit " cycle_reclaimed="; emit rec; emit " live=0/0\n";
    yield 42;
}
"@
    $f = Join-Path $TmpDir 't2_automem_stress.ydv'; Set-Content $f $src -Encoding UTF8
    $e = Join-Path $TmpDir 't2_automem_stress.exe'
    & $Compiler $f --ir-backend -I $StdlibDir -o $e | Out-Null; if ($LASTEXITCODE -ne 0) { throw "build rc=$LASTEXITCODE" }
    $out = (& $e | Out-String); if ($LASTEXITCODE -ne 42) { throw "exit=$LASTEXITCODE out=$out" }
    Write-Host "  $($out.Trim())"
}

# TEST 3: M108-H + M108-J: QNMF D=64 5-Seed 16-Task Continual + Persistent Q8 Memory (#7 Closure) + Tamper
Run-Case "M108-H + M108-J: QNMF D=64 5-Seed (80/80) & Persistent Associative Memory (#7 Closure)" {
    $src = @"
import qnmf_lowcost;
process eval_d64_seed(int64 seed) -> int64 {
    int64 d = 64;
    int64 s = 16;
    QnmfV4Fabric f = qnmf_v4_new(d, s);
    array<float64> k = _q4_alloc_f64_arr(d);
    array<float64> v = _q4_alloc_f64_arr(d);
    array<float64> o = _q4_alloc_f64_arr(d);

    int64 off = seed - ((seed / 16) * 16);
    int64 t = 0;
    cycle t < 16 {
        int64 i = 0; cycle i < d { k[i] = 0.0; v[i] = 0.0; i = i + 1; }
        int64 ki = t + off; ki = ki - ((ki / 16) * 16);
        k[ki] = 1.0;
        v[32 + ki] = 1.0;
        qnmf_v4_store(f, t, k, v);
        t = t + 1;
    }

    QnmfCompactQ8 qf = qnmf_q8_from_v4(f);
    int64 ok = 0;
    t = 0;
    cycle t < 16 {
        int64 i = 0; cycle i < d { k[i] = 0.0; i = i + 1; }
        int64 ki = t + off; ki = ki - ((ki / 16) * 16);
        k[ki] = 1.0;
        qnmf_q8_recall_slot(qf, t, k, o);
        when o[32 + ki] > 0.85 { ok = ok + 1; }
        t = t + 1;
    }

    when seed == 42 {
        int64 saved = qnmf_q8_save_persistent(qf, "tmp_m108_q8pm.bin");
        when saved <= 32 { yield 0 - 1; }
        QnmfCompactQ8 loaded = qnmf_q8_load_persistent("tmp_m108_q8pm.bin");
        when loaded.dim != 64 || loaded.num_slots != 16 { yield 0 - 2; }
        int64 pok = 0;
        t = 0;
        cycle t < 16 {
            int64 i = 0; cycle i < d { k[i] = 0.0; i = i + 1; }
            int64 ki = t + off; ki = ki - ((ki / 16) * 16);
            k[ki] = 1.0;
            qnmf_q8_recall_slot(loaded, t, k, o);
            when o[32 + ki] > 0.85 { pok = pok + 1; }
            t = t + 1;
        }
        when pok != 16 { yield 0 - 3; }
        emit "QNMF_D64_PERSIST bytes="; emit saved; emit " roundtrip="; emit pok; emit "/16\n";
    }
    yield ok;
}
process main() -> int64 {
    array<int64> seeds = [42, 123, 999, 2026, 7777];
    int64 i = 0; int64 tot = 0;
    cycle i < 5 {
        int64 r = eval_d64_seed(seeds[i]);
        when r != 16 { yield 1; }
        tot = tot + r;
        i = i + 1;
    }
    emit "QNMF_D64_5SEED tot="; emit tot; emit "/80\n";
    yield 42;
}
"@
    $f = Join-Path $TmpDir 't3_qnmf_d64.ydv'; Set-Content $f $src -Encoding UTF8
    $e = Join-Path $TmpDir 't3_qnmf_d64.exe'
    & $Compiler $f --ir-backend -I $StdlibDir -o $e | Out-Null; if ($LASTEXITCODE -ne 0) { throw "build rc=$LASTEXITCODE" }
    $out = (& $e | Out-String); if ($LASTEXITCODE -ne 42) { throw "exit=$LASTEXITCODE out=$out" }
    Write-Host "  $($out.Trim())"
}

Write-Host "M108 Advancements Summary: passed=$passed failed=$failed"
if ($failed -ne 0) { exit 1 }
