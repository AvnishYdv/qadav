# M116–M118+ — Separate Research Track Roadmap

Qadav v1.0 language, compiler, runtime, stdlib, and developer-tool closure (`M111–M115`) is complete on Windows x64. The following independent research milestones remain separated from v1.0 language closure and will be evaluated with strict baselines, held-out generalization, and real hardware measurements:

## M116+: QNMF & Qadav-Native AI Computation
- Scale `QnmfCompactQ8` and `stdlib/qnmf_v4.ydv` / `stdlib/nn_native.ydv` beyond `D=64` on real sequence/reasoning benchmarks with parameter-normalized Transformer and SSM baselines.
- Expand AI-Native IR (`T_MATMUL`, `T_ADD`, `T_RELU`, `T_FUSED_LINEAR_RELU`) with multi-layer fusion, VEX AVX2 tiled kernels, and calibrated abstention/uncertainty benchmarks.

## M117+: Quantum-Inspired Computation & Mathematical Architectures
- Advance the 25 computational innovations (currently `18/25` verified, `72.0%` unweighted / `74.0%` weighted; `#24` rejected; `#20` QPU hardware-blocked) with comparative ablations against classical baselines.
- Develop Qadav-native tensor-network, hyperdimensional, and constrained-optimization solvers where measurable speedup or memory reduction is demonstrated.

## M118+: Cross-Platform & Distributed Hardware Verification
- Execute `elf_emitter.ydv` (`ET_EXEC`) on a real Linux x86-64 host/container (`WSL_RC=50` currently blocked on this Windows host).
- Execute `macho_emitter.ydv` (`MH_EXECUTE`) on real macOS arm64/x86-64 hardware.
- Benchmark `stdlib/dist_sched.ydv` and WinSock2/TCP workers across physical multi-machine nodes with real network latency and fault-tolerance measurements.
