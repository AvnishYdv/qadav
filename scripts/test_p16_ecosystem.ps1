$ErrorActionPreference = "Stop"
$qyn = ".\bin\qyn_native.exe"
New-Item -ItemType Directory -Force -Path TMP\p16_interop | Out-Null
New-Item -ItemType Directory -Force -Path TMP\p16_suite | Out-Null

Write-Host "=== P16 TEST 1: Native DLL Compilation (--dll + export process) ==="
& $qyn examples\p16_qadav_lib.ydv --dll -o TMP\p16_interop\qadav_math.dll
if ($LASTEXITCODE -ne 0) { throw "qadav_math.dll compile failed" }

Write-Host "=== P16 TEST 2: Python ctypes Interop ==="
python -c "
import ctypes, os
dll = ctypes.CDLL(os.path.abspath('TMP/p16_interop/qadav_math.dll'))
dll.qdv_abi_version.restype = ctypes.c_int64
dll.qdv_add_mul.argtypes = [ctypes.c_int64, ctypes.c_int64, ctypes.c_int64]
dll.qdv_add_mul.restype = ctypes.c_int64
dll.qdv_fnv1a_buf.argtypes = [ctypes.c_void_p, ctypes.c_int64]
dll.qdv_fnv1a_buf.restype = ctypes.c_int64
dll.qdv_dot_i64.argtypes = [ctypes.c_void_p, ctypes.c_void_p, ctypes.c_int64]
dll.qdv_dot_i64.restype = ctypes.c_int64
assert dll.qdv_abi_version() == 65536
assert dll.qdv_add_mul(17, 25, 3) == 126
assert dll.qdv_fnv1a_buf(None, 5) == -1
assert dll.qdv_fnv1a_buf(b'QADAV_QIC_V1', -1) == -2
a = (ctypes.c_int64 * 4)(2, -3, 5, 7)
b = (ctypes.c_int64 * 4)(4, 10, -2, 6)
assert dll.qdv_dot_i64(a, b, 4) == 10
print('PY_INTEROP=PASS')
"
if ($LASTEXITCODE -ne 0) { throw "Python interop failed" }

Write-Host "=== P16 TEST 3: Rust & Go Interop ==="
& .\TMP\p16_interop\host_rs.exe
if ($LASTEXITCODE -ne 0) { throw "Rust interop failed" }
go run TMP\p16_interop\host_go.go
if ($LASTEXITCODE -ne 0) { throw "Go interop failed" }

Write-Host "=== P16 TEST 4: QNMF 4-Config Controlled Ablation ==="
& $qyn examples\p16_qnmf_ablation.ydv -o TMP\p16_suite\p16_ablation.exe
if ($LASTEXITCODE -ne 0) { throw "p16_qnmf_ablation compile failed" }
& .\TMP\p16_suite\p16_ablation.exe
if ($LASTEXITCODE -ne 0) { throw "p16_qnmf_ablation runtime failed" }

Write-Host "=== P16 TEST 5: .qnmf v2 FIPS-202 SHA3-256 Checkpoint & Tamper ==="
& $qyn examples\p16_qnmf_v2_sha3.ydv -I internal\qadav_native -o TMP\p16_suite\p16_qnmf_v2.exe
if ($LASTEXITCODE -ne 0) { throw "p16_qnmf_v2_sha3 compile failed" }
& .\TMP\p16_suite\p16_qnmf_v2.exe
if ($LASTEXITCODE -ne 0) { throw "p16_qnmf_v2_sha3 runtime failed" }

Write-Host "=== P16 TEST 6: Cluster Checkpoint, Dup-Prevention & Recovery ==="
& $qyn examples\p14_cluster_worker.ydv -o TMP\p15_cluster\p14_worker.exe
if ($LASTEXITCODE -ne 0) { throw "p14_cluster_worker compile failed" }
& $qyn examples\p16_cluster_checkpoint_coord.ydv -o TMP\p16_suite\p16_cluster_ckpt.exe
if ($LASTEXITCODE -ne 0) { throw "p16_cluster_checkpoint_coord compile failed" }
& .\TMP\p16_suite\p16_cluster_ckpt.exe
if ($LASTEXITCODE -ne 0) { throw "p16_cluster_checkpoint_coord runtime failed" }

Write-Host "=== P16 TEST 7: Comparative Kernel ==="
& $qyn examples\p16_bench_kernel.ydv -o TMP\p16_suite\p16_bench.exe
if ($LASTEXITCODE -ne 0) { throw "p16_bench_kernel compile failed" }
& .\TMP\p16_suite\p16_bench.exe
if ($LASTEXITCODE -ne 0) { throw "p16_bench_kernel runtime failed" }

Write-Host "ALL P16 ECOSYSTEM TESTS PASSED"