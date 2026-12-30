# Learn Qadav (2/3): Native AI & QNMF-v8

Qadav ships native pure-`.ydv` AI modules in `stdlib/` (zero Python/PyTorch required):
- `stdlib/nn_native.ydv` — `NativeMLP`
- `stdlib/transformer_native.ydv` — `NativeTransformer`
- `stdlib/qnmf_v8.ydv` — `QnmfV8Model` (`O(N)` recurrent/state-space memory)
- `stdlib/gpu_accel.ydv` — dynamic CUDA / Vulkan / AVX2 hardware probe
- `stdlib/patents_ext.ydv` — `QEMWV` (SHA3-256 weight vault), `AAD` (margin/variance abstention), and 25 total technical implementations

## Minimal QNMF-v8 Example
See [examples/qadav_neural_studio/gui_app.ydv](file:///c:/Users/avnis/Downloads/Qadav/examples/qadav_neural_studio/gui_app.ydv) for a full 3-model desktop app (`QNMF-v8`, `NativeTransformer`, `NativeMLP`) with dataset loading, magic-header checkpoint save/load, and a live `GDI32` loss chart.
