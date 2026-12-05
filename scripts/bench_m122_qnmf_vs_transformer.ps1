$ErrorActionPreference = "Stop"
$Root = (Resolve-Path "$PSScriptRoot\..").Path
Set-Location $Root
$Compiler = Join-Path $Root "bin\qyn_native.exe"
$Stdlib = Join-Path $Root "stdlib"
$Tmp = Join-Path $Root "TMP\m122_qnmf_bench"
if (Test-Path $Tmp) { Remove-Item $Tmp -Recurse -Force }
New-Item -ItemType Directory -Force -Path $Tmp | Out-Null

$benchCode = @'
import qnmf_v5;
import transformer_native;
declare i64 @GetTickCount64()
declare i64 @VirtualAlloc(i64, i64, i64, i64)
declare void @pe_set_u64(i64, i64, i64)

process _alloc_i64(int64 n) -> array<int64> {
    int64 hdr = VirtualAlloc(0, 32, 12288, 4);
    int64 data = VirtualAlloc(0, (n + 1) * 8, 12288, 4);
    pe_set_u64(hdr, 0, data);
    pe_set_u64(hdr, 8, n);
    pe_set_u64(hdr, 16, n);
    yield hdr;
}

process run_n(int64 n, int64 iters) -> int64 {
    int64 dm = 32;
    int64 vocab = 16;
    QnmfV5Model qm = qv5_new(vocab, dm, n, 42);
    NativeTransformer tf = tf_new(vocab, dm, 2, dm * 2, n, 42);
    array<int64> toks = _alloc_i64(n);
    int64 i = 0;
    cycle i < n { toks[i] = i - (i / vocab) * vocab; i = i + 1; }

    int64 t0 = GetTickCount64();
    int64 r = 0;
    cycle r < iters {
        qv5_forward_seq(qm, toks, n);
        r = r + 1;
    }
    int64 t1 = GetTickCount64();
    int64 q_ms = t1 - t0;

    int64 t2 = GetTickCount64();
    r = 0;
    cycle r < iters {
        tf_forward_seq(tf, toks, n);
        r = r + 1;
    }
    int64 t3 = GetTickCount64();
    int64 tf_ms = t3 - t2;

    emit n;
    emit q_ms;
    emit tf_ms;
    yield 0;
}

process main() -> int64 {
    run_n(64, 15);
    run_n(128, 10);
    run_n(256, 5);
    run_n(512, 5);
    yield 0;
}
'@

$ydv = Join-Path $Tmp "qnmf_vs_tf.ydv"
$exe = Join-Path $Tmp "qnmf_vs_tf.exe"
[System.IO.File]::WriteAllText($ydv, $benchCode, [System.Text.Encoding]::UTF8)
& $Compiler $ydv -I $Stdlib --ir-backend -o $exe | Out-Null
if ($LASTEXITCODE -ne 0) { throw "Compile failed rc=$LASTEXITCODE" }
$out = & $exe
$nums = @($out | Where-Object { $_ -match '^-?\d+$' } | ForEach-Object { [int64]$_ })
Write-Host "=== M122 AVX2-Accelerated QNMF-v5 vs NativeTransformer (D=32, Causal Forward) ==="
for ($idx = 0; $idx -lt $nums.Count; $idx += 3) {
    $n = $nums[$idx]
    $qms = $nums[$idx + 1]
    $tfms = $nums[$idx + 2]
    $spd = if ($qms -gt 0) { [math]::Round($tfms / $qms, 2) } else { [double]$tfms }
    Write-Host ("N={0,3} | QNMF-v5(AVX2)={1,5} ms | NativeTransformer={2,5} ms | Speedup={3}x" -f $n, $qms, $tfms, $spd)
}
