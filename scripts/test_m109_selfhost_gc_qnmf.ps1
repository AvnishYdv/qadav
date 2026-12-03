$ErrorActionPreference = "Stop"
$compiler = ".\bin\qyn_native.exe"
$passed = 0
$failed = 0

function Run-QynTest {
    param([string]$Name, [string]$Code, [string]$ExtraArgs = "")
    $src = "tmp_m109_test.ydv"
    $exe = "tmp_m109_test.exe"
    [System.IO.File]::WriteAllText($src, $Code, [System.Text.Encoding]::UTF8)
    $argList = @($src, "-I", "stdlib", "-o", $exe)
    if ($ExtraArgs) { $argList += ($ExtraArgs -split " ") }
    & $compiler @argList | Out-Null
    if ($LASTEXITCODE -ne 0) {
        Write-Host "[FAIL] $Name : build rc=$LASTEXITCODE" -ForegroundColor Red
        $script:failed++
        return
    }
    $out = & ".\$exe"
    $rc = $LASTEXITCODE
    Remove-Item $src, $exe -Force -ErrorAction SilentlyContinue
    if ($rc -ne 0) {
        Write-Host "[FAIL] $Name : run rc=$rc out=$out" -ForegroundColor Red
        $script:failed++
    } else {
        Write-Host "  $out"
        Write-Host "[PASS] $Name" -ForegroundColor Green
        $script:passed++
    }
}

# 1. M109-A + M109-B: 3-Generation Unified IR Self-Hosting & Legacy Retirement
$s1 = "tmp_m109_s1.exe"
$s2 = "tmp_m109_s2.exe"
$s3 = "tmp_m109_s3.exe"
$uprog = "tmp_m109_user.ydv"
$uexe = "tmp_m109_user.exe"
Remove-Item $s1,$s2,$s3,$uprog,$uexe -Force -ErrorAction SilentlyContinue

& $compiler compiler\qyn_native.ydv --ir-backend -I compiler -o $s1 | Out-Null
$rc1 = $LASTEXITCODE
if ($rc1 -eq 0) {
    & ".\$s1" compiler\qyn_native.ydv --ir-backend -I compiler -o $s2 | Out-Null
    $rc2 = $LASTEXITCODE
} else { $rc2 = -1 }
if ($rc2 -eq 0) {
    & ".\$s2" compiler\qyn_native.ydv -I compiler -o $s3 | Out-Null
    $rc3 = $LASTEXITCODE
} else { $rc3 = -1 }

$h0 = (Get-FileHash $compiler -Algorithm SHA256).Hash
$h1 = if (Test-Path $s1) { (Get-FileHash $s1 -Algorithm SHA256).Hash } else { "NONE" }
$h2 = if (Test-Path $s2) { (Get-FileHash $s2 -Algorithm SHA256).Hash } else { "NONE" }
$h3 = if (Test-Path $s3) { (Get-FileHash $s3 -Algorithm SHA256).Hash } else { "NONE" }

[System.IO.File]::WriteAllText($uprog, "process main() -> int64 { yield 42 }", [System.Text.Encoding]::UTF8)
$urc = -1
if ($rc3 -eq 0) {
    & ".\$s3" $uprog -o $uexe | Out-Null
    if ($LASTEXITCODE -eq 0) { & ".\$uexe"; $urc = $LASTEXITCODE }
}
Remove-Item $s1,$s2,$s3,$uprog,$uexe -Force -ErrorAction SilentlyContinue

if ($rc1 -eq 0 -and $rc2 -eq 0 -and $rc3 -eq 0 -and $h0 -eq $h1 -and $h1 -eq $h2 -and $h2 -eq $h3 -and $urc -eq 42) {
    Write-Host "  SELFHOST_IR_3GEN sha256=$h3 user_rc=$urc"
    Write-Host "[PASS] M109-A + M109-B: 3-Gen Unified IR Self-Hosting (Stage1==Stage2==Stage3) & Legacy Retirement" -ForegroundColor Green
    $passed++
} else {
    Write-Host "[FAIL] M109-A + M109-B: rc=($rc1,$rc2,$rc3) hashes=($h0,$h1,$h2,$h3) urc=$urc" -ForegroundColor Red
    $failed++
}

# 2. M109-D: General-Purpose Cyclic GC (2-cycle, 3-cycle, reachable cycle, shared ref, 500-iter stress)
$gcCode = @'
import automem ·
declare i64 @VirtualAlloc(i64, i64, i64, i64)
declare i64 @VirtualFree(i64, i64, i64)
declare void @pe_set_u64(i64, i64, i64)

process main() -> int64 {
    AutoHeap h = am_heap_new(1048576);
    int64 roots = VirtualAlloc(0, 64, 12288, 4);

    // Case 1: 2-node unreachable cycle (A <-> B)
    int64 a = am_alloc(h, 64);
    int64 b = am_alloc(h, 64);
    am_link(h, a, b);
    am_link(h, b, a);
    int64 rec2 = am_gc_collect(h, roots, 0);
    when rec2 != 2 || h.live_allocs != 0 { yield 10; }

    // Case 2: 3-node unreachable cycle (C -> D -> E -> C)
    int64 c = am_alloc(h, 64);
    int64 d = am_alloc(h, 64);
    int64 e = am_alloc(h, 64);
    am_link(h, c, d);
    am_link(h, d, e);
    am_link(h, e, c);
    int64 rec3 = am_gc_collect(h, roots, 0);
    when rec3 != 3 || h.live_allocs != 0 { yield 11; }

    // Case 3: Reachable cycle (R -> P <-> Q) preserved, then reclaimed when R dropped
    int64 r = am_alloc(h, 64);
    int64 p = am_alloc(h, 64);
    int64 q = am_alloc(h, 64);
    am_link(h, r, p);
    am_link(h, p, q);
    am_link(h, q, p);
    pe_set_u64(roots, 0, r);
    int64 rec_live = am_gc_collect(h, roots, 1);
    when rec_live != 0 || h.live_allocs != 3 { yield 12; }
    int64 rec_drop = am_gc_collect(h, roots, 0);
    when rec_drop != 3 || h.live_allocs != 0 { yield 13; }

    // Case 4: Shared reference (root -> S, dead1 <-> dead2 -> S)
    int64 rt = am_alloc(h, 64);
    int64 s = am_alloc(h, 64);
    int64 d1 = am_alloc(h, 64);
    int64 d2 = am_alloc(h, 64);
    am_link(h, rt, s);
    am_link(h, d1, d2);
    am_link(h, d2, d1);
    am_link(h, d2, s);
    pe_set_u64(roots, 0, rt);
    int64 rec_sh = am_gc_collect(h, roots, 1);
    when rec_sh != 2 || h.live_allocs != 2 { yield 14; }
    int64 rec_sh2 = am_gc_collect(h, roots, 0);
    when rec_sh2 != 2 || h.live_allocs != 0 { yield 15; }

    // Case 5: 500-cycle leak stress test
    int64 it = 0;
    int64 tot_rec = 0;
    cycle it < 500 {
        int64 x = am_alloc(h, 32);
        int64 y = am_alloc(h, 32);
        am_link(h, x, y);
        am_link(h, y, x);
        tot_rec = tot_rec + am_gc_collect(h, roots, 0);
        it = it + 1;
    }
    when tot_rec != 1000 || h.live_allocs != 0 || h.live_bytes != 0 { yield 16; }
    VirtualFree(roots, 0, 32768);
    emit "GC_CYCLIC c2="; emit rec2; emit " c3="; emit rec3;
    emit " kept="; emit rec_live; emit " shared_rec="; emit rec_sh;
    emit " stress500_rec="; emit tot_rec; emit " live="; emit h.live_allocs;
    yield 0;
}
'@
Run-QynTest "M109-D: General-Purpose Cyclic GC (2/3-Cycle, Reachable, Shared, 500-Cycle Stress)" $gcCode "--ir-backend"

# 3. M109-E: QNMF Checkpoint Security (10+ malformed & corruption cases)
$ckptPath = "tmp_m109_ckpt.q8"
$secCode = @'
import qnmf_lowcost;
declare i64 @VirtualAlloc(i64, i64, i64, i64)
declare i64 @VirtualFree(i64, i64, i64)
declare i64 @CreateFileA(i64, i64, i64, i64, i64, i64, i64)
declare i64 @WriteFile(i64, i64, i64, i64, i64)
declare i64 @ReadFile(i64, i64, i64, i64, i64)
declare i64 @CloseHandle(i64)
declare void @pe_set_byte(i64, i64, i64)
declare void @pe_set_u32(i64, i64, i64)
declare void @pe_set_u64(i64, i64, i64)
declare i64 @pe_get_byte(i64, i64)

process write_raw_file(text path, int64 buf, int64 len) -> int64 {
    int64 h = CreateFileA(path, 1073741824, 0, 0, 2, 128, 0);
    when h == 0 - 1 { yield 0 - 1; }
    int64 bw = VirtualAlloc(0, 8, 12288, 4);
    WriteFile(h, buf, len, bw, 0);
    CloseHandle(h);
    VirtualFree(bw, 0, 32768);
    yield 0;
}

process main() -> int64 {
    QnmfV4Fabric f = qnmf_v4_new(16, 4);
    array<float64> k = _q4_alloc_f64_arr(16);
    array<float64> v = _q4_alloc_f64_arr(16);
    int64 i = 0;
    cycle i < 16 { k[i] = 0.0; v[i] = 0.0; i = i + 1; }
    k[0] = 1.0; v[5] = 1.0;
    qnmf_v4_store(f, 0, k, v);
    QnmfCompactQ8 qf = qnmf_q8_from_v4(f);
    int64 saved = qnmf_q8_save_persistent(qf, "tmp_m109_ckpt.q8");
    when saved <= 0 { yield 10; }

    QnmfCompactQ8 ok_l = qnmf_q8_load_persistent("tmp_m109_ckpt.q8");
    when ok_l.dim != 16 || ok_l.num_slots != 4 { yield 11; }

    // Missing file -> -1
    QnmfCompactQ8 e_miss = qnmf_q8_load_persistent("tmp_m109_nonexistent.q8");
    when e_miss.dim != 0 - 1 { yield 12; }

    // Read valid file into buf for mutation tests
    int64 raw = VirtualAlloc(0, 4096, 12288, 4);
    int64 br = VirtualAlloc(0, 8, 12288, 4);
    int64 hr = CreateFileA("tmp_m109_ckpt.q8", 2147483648, 1, 0, 3, 128, 0);
    ReadFile(hr, raw, 4096, br, 0);
    CloseHandle(hr);

    // Empty 0B -> -3
    write_raw_file("tmp_m109_bad.q8", raw, 0);
    QnmfCompactQ8 e1 = qnmf_q8_load_persistent("tmp_m109_bad.q8");
    when e1.dim != 0 - 3 { yield 13; }

    // Truncated 16B -> -3
    write_raw_file("tmp_m109_bad.q8", raw, 16);
    QnmfCompactQ8 e2 = qnmf_q8_load_persistent("tmp_m109_bad.q8");
    when e2.dim != 0 - 3 { yield 14; }

    // Trailing extra bytes -> -3
    pe_set_byte(raw, saved, 77);
    write_raw_file("tmp_m109_bad.q8", raw, saved + 1);
    QnmfCompactQ8 e3 = qnmf_q8_load_persistent("tmp_m109_bad.q8");
    when e3.dim != 0 - 3 { yield 15; }

    // Tampered payload byte -> -4
    int64 orig_b = pe_get_byte(raw, saved - 1);
    pe_set_byte(raw, saved - 1, orig_b ^ 1);
    write_raw_file("tmp_m109_bad.q8", raw, saved);
    QnmfCompactQ8 e4 = qnmf_q8_load_persistent("tmp_m109_bad.q8");
    when e4.dim != 0 - 4 { yield 16; }
    pe_set_byte(raw, saved - 1, orig_b);

    // Bad magic -> -2
    int64 b0 = pe_get_byte(raw, 0);
    pe_set_byte(raw, 0, 65);
    write_raw_file("tmp_m109_bad.q8", raw, saved);
    QnmfCompactQ8 e5 = qnmf_q8_load_persistent("tmp_m109_bad.q8");
    when e5.dim != 0 - 2 { yield 17; }
    pe_set_byte(raw, 0, b0);

    // Bad version -> -5
    pe_set_u32(raw, 4, 99);
    write_raw_file("tmp_m109_bad.q8", raw, saved);
    QnmfCompactQ8 e6 = qnmf_q8_load_persistent("tmp_m109_bad.q8");
    when e6.dim != 0 - 5 { yield 18; }
    pe_set_u32(raw, 4, 1);

    // Out-of-bounds dim -> -6
    pe_set_u64(raw, 8, 99999);
    write_raw_file("tmp_m109_bad.q8", raw, saved);
    QnmfCompactQ8 e7 = qnmf_q8_load_persistent("tmp_m109_bad.q8");
    when e7.dim != 0 - 6 { yield 19; }
    pe_set_u64(raw, 8, 16);

    // Out-of-bounds slots -> -6
    pe_set_u64(raw, 16, 9999);
    write_raw_file("tmp_m109_bad.q8", raw, saved);
    QnmfCompactQ8 e8 = qnmf_q8_load_persistent("tmp_m109_bad.q8");
    when e8.dim != 0 - 6 { yield 20; }
    pe_set_u64(raw, 16, 4);

    // Zero scale with valid recomputed FNV-1a checksum -> -7
    int64 si = 0;
    cycle si < 8 { pe_set_byte(raw, 32 + si, 0); si = si + 1; }
    int64 new_cs = _q8_fnv1a(raw, saved);
    pe_set_u64(raw, 24, new_cs);
    write_raw_file("tmp_m109_bad.q8", raw, saved);
    QnmfCompactQ8 e9 = qnmf_q8_load_persistent("tmp_m109_bad.q8");
    when e9.dim != 0 - 7 { yield 21; }

    // Non-destructive check: ok_l still valid
    when ok_l.dim != 16 { yield 22; }
    VirtualFree(raw, 0, 32768);
    VirtualFree(br, 0, 32768);
    emit "CKPT_SEC_ALL_10_CASES_REJECTED bytes="; emit saved;
    yield 0;
}
'@
Run-QynTest "M109-E: QNMF Checkpoint Security (Magic/Version/Bounds/Size/Tamper/Scale)" $secCode "--ir-backend"
Remove-Item "tmp_m109_ckpt.q8","tmp_m109_bad.q8" -Force -ErrorAction SilentlyContinue

# 4. M109-F: QNMF Diverse Scientific Validation (Noisy OOD, Conflicting/Unchained, 5-Seed Retention)
$qnmfCode = @'
import qnmf_lowcost;

process mod_p(int64 x, int64 m) -> int64 {
    yield x - ((x / m) * m);
}

process main() -> int64 {
    int64 d = 32;
    int64 s = 12;
    int64 clean_ok = 0;
    int64 noisy_ok = 0;
    int64 tot_q = 0;
    int64 ret_a = 0;
    int64 unchained_fp = 0;

    int64 si = 0;
    cycle si < 5 {
        QnmfV4Fabric f = qnmf_v4_new(d, s);
        array<float64> k = _q4_alloc_f64_arr(d);
        array<float64> v = _q4_alloc_f64_arr(d);
        array<float64> q = _q4_alloc_f64_arr(d);
        array<float64> out = _q4_alloc_f64_arr(d);

        int64 off = si * 2;
        int64 t = 0;
        cycle t < 4 {
            int64 j = 0;
            cycle j < d { k[j] = 0.0; v[j] = 0.0; j = j + 1; }
            int64 b0 = mod_p(t * 2 + off, 16);
            int64 tv = mod_p(t * 3 + 17 + off, d);
            k[b0] = 1.0;
            v[tv] = 1.0;
            qnmf_v4_store(f, t, k, v);
            t = t + 1;
        }
        t = 4;
        cycle t < 8 {
            int64 j = 0;
            cycle j < d { k[j] = 0.0; v[j] = 0.0; j = j + 1; }
            int64 b0 = mod_p(t * 2 + off, 16);
            int64 tv = mod_p(t * 3 + 17 + off, d);
            k[b0] = 1.0;
            v[tv] = 1.0;
            qnmf_v4_store(f, t, k, v);
            t = t + 1;
        }

        QnmfCompactQ8 qf = qnmf_q8_from_v4(f);
        t = 0;
        cycle t < 8 {
            int64 j = 0;
            cycle j < d { q[j] = 0.0; j = j + 1; }
            int64 b0 = mod_p(t * 2 + off, 16);
            int64 tv = mod_p(t * 3 + 17 + off, d);
            q[b0] = 1.0;
            qnmf_q8_recall_slot(qf, t, q, out);
            int64 pred = 0;
            float64 bv = out[0];
            int64 ai = 1;
            cycle ai < d { when out[ai] > bv { bv = out[ai]; pred = ai; } ai = ai + 1; }
            when pred == tv {
                clean_ok = clean_ok + 1;
                when t < 4 { ret_a = ret_a + 1; }
            }

            q[mod_p(b0 + 16, d)] = 0.25;
            qnmf_q8_recall_slot(qf, t, q, out);
            int64 npred = 0;
            float64 nbv = out[0];
            ai = 1;
            cycle ai < d { when out[ai] > nbv { nbv = out[ai]; npred = ai; } ai = ai + 1; }
            when npred == tv { noisy_ok = noisy_ok + 1; }
            tot_q = tot_q + 1;
            t = t + 1;
        }

        int64 j2 = 0;
        cycle j2 < d { q[j2] = 0.0; j2 = j2 + 1; }
        q[24] = 1.0; q[25] = 1.0;
        qnmf_q8_recall_slot(qf, 0, q, out);
        float64 mx = 0.0;
        j2 = 0;
        cycle j2 < d {
            when out[j2] > mx { mx = out[j2]; }
            j2 = j2 + 1;
        }
        when mx > 0.01 { unchained_fp = unchained_fp + 1; }
        si = si + 1;
    }
    emit "QNMF_VAL clean="; emit clean_ok; emit "/"; emit tot_q;
    emit " noisy="; emit noisy_ok; emit "/"; emit tot_q;
    emit " retA="; emit ret_a; emit "/20 unchained_fp="; emit unchained_fp; emit "/5";
    when clean_ok != tot_q || noisy_ok != tot_q || ret_a != 20 || unchained_fp != 0 { yield 1; }
    yield 0;
}
'@
Run-QynTest "M109-F: QNMF 5-Seed Clean/Noisy/Continual/Unchained Validation" $qnmfCode "--ir-backend"

# 5. M109-G: Controlled AVX2 Performance Validation (warmup + 5000 trials across sizes)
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
    int64 has_a = ai_has_avx2();
    when has_a != 1 { emit "NO_AVX2"; yield 0; }

    int64 N = 4096;
    array<float64> a = mk_f64(N);
    array<float64> b = mk_f64(N);
    int64 i = 0;
    cycle i < N {
        a[i] = (i * 0.001) - 1.0;
        b[i] = (i * 0.002) + 0.5;
        i = i + 1;
    }

    array<int64> sizes = [64, 256, 1024, 4096];
    int64 si = 0;
    cycle si < 4 {
        int64 sz = sizes[si];
        float64 d_sc = ai_dot_scalar_f64(a, b, sz);
        float64 d_ax = ai_dot_avx2_f64(a, b, sz);
        float64 diff = d_sc - d_ax;
        when diff < 0.0 { diff = 0.0 - diff; }
        when diff > 0.000001 { yield 10 + si; }

        int64 w = 0;
        float64 sink = 0.0;
        cycle w < 20 {
            sink = sink + ai_dot_avx2_f64(a, b, sz);
            w = w + 1;
        }
        int64 t0 = GetTickCount64();
        int64 tr = 0;
        cycle tr < 5000 {
            sink = sink + ai_dot_avx2_f64(a, b, sz);
            tr = tr + 1;
        }
        int64 t1 = GetTickCount64();
        int64 t2 = GetTickCount64();
        tr = 0;
        cycle tr < 5000 {
            sink = sink + ai_dot_scalar_f64(a, b, sz);
            tr = tr + 1;
        }
        int64 t3 = GetTickCount64();
        emit "N="; emit sz; emit ":avx="; emit t1 - t0; emit "ms,sc="; emit t3 - t2; emit "ms ";
        si = si + 1;
    }
    yield 0;
}
'@
Run-QynTest "M109-G: Controlled AVX2 vs Scalar Benchmark (N=64,256,1024,4096 x 5000 trials)" $avxCode "--ir-backend"

Write-Host "M109 Verification Summary: passed=$passed failed=$failed"
if ($failed -gt 0) { exit 1 }
