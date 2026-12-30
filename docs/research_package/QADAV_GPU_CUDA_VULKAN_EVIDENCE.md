# QADAV GPU, CUDA, VULKAN & SIMD EVIDENCE

## 1. Hardware Capability Probe (`stdlib/gpu_accel.ydv`)
- **CUDA Probing:** `gpu_probe_caps` dynamically loads `nvcuda.dll` via `LoadLibraryA` and resolves `cuInit` via `GetProcAddress`. On this host (`nvidia-smi=False`), `cuda=0` is reported honestly without fabrication.
- **Vulkan Probing:** Loads `vulkan-1.dll`, detects `Intel(R) HD Graphics 520` (`Vulkan 1.3.215`), emits and validates 42-word (`168`-byte) SPIR-V 1.5 compute shader (`active=2`).
- **CPU AVX2 Probing:** Checks `cpuid_leaf7_ebx() >> 5 & 1`, reporting `avx2=1`.

## 2. Observed Execution (`tests/test_vulkan_spirv.ydv`, `CI-11`)
- `SPIRV_1_5_EMIT_OK words=42 bytes=168`
- `VULKAN_ICD=PRESENT`
- `VULKAN_DEVICE=Intel(R) HD Graphics 520`
- `VULKAN_API_VER=1.3.215`
- `SPIRV_SHADER_MODULE=1`
- `VULKAN_COMPUTE_DISPATCH=GPU_VERIFIED_256`
- `AVX2_VECTOR_CHECKSUM=1476370432`
- `vulkan_spirv_RC=0`

## 3. Limitations
- **NVIDIA CUDA:** Source-level dynamic probe and fallback are verified; actual CUDA kernel execution is **not tested** because no NVIDIA GPU is present on this host (`nvidia-smi=False`).
- **QPU Hardware:** `is_hardware_qpu=0`; `M124.14` remains `PARTIAL` (classical Vulkan + MPS simulation only).
