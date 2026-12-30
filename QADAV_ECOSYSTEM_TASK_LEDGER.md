# QADAV ECOSYSTEM UNIFIED TASK LEDGER (`M124.1–M124.15` ONLY)

- **Branch:** `ecosystem-hardening`
- **Primary Language:** Pure `.ydv` (`EXT_CORE_FILES=0`, static PE import `KERNEL32.dll` only)

| ID | Component | Source Location | Status | Dependencies | Remaining Work |
|---|---|---|---|---|---|
| **ECO-01** | Compiler, IR, AVX2, Self-Host Bootstrap | `compiler/*.ydv`, `tools/qadav_boot.ydv` | **DONE** | None | Scalar/matmul gap vs Rust (`LLVM -O`) loop unrolling & direct array indexing |
| **ECO-02** | GUI Framework (Events, Controls, Unicode, Drag-Drop, Dialogs, Layout, Clipboard, Charts) | `stdlib/gui_win32.ydv` | **DONE** (core) / **PARTIAL** | `USER32`, `GDI32`, `COMDLG32`, `SHELL32`, `COMCTL32` | Full nested flex/grid layout engine & `TVM_INSERTITEM`/`TCM_INSERTITEM` item helpers |
| **ECO-03** | Native Desktop IDE | `examples/qadav_ide/qadav_ide.ydv` | **DONE** (base) / **PARTIAL** | `gui_win32`, `qyn_cli` | Background pipe streaming while child runs, debugger step integration, `qpk` UI panel |
| **ECO-04** | File Viewer (`>2 KB`, Clipboard, Resize) | `examples/gui_file_viewer/file_viewer.ydv` | **DONE** | `gui_win32` | Wide-char `SetWindowTextW` rendering wired in default interactive Open path |
| **ECO-05** | 3-Model Neural Studio & 25/25 Innovations | `examples/qadav_neural_studio/`, `stdlib/patents_ext.ydv` | **DONE** (`25/25`) / **PARTIAL** | `qnmf_v8`, `transformer_native`, `nn_native`, `gpu_accel` | Full multi-layer checkpoints for `NativeTransformer` & `NativeMLP` + large public dataset |
| **ECO-06** | WebSocket RFC 6455 Framing | `stdlib/websocket.ydv` | **DONE** (framing) | `http` | Live TCP upgrade handshake server loop + SHA-1 accept key |
| **ECO-07** | HTTP/2 RFC 9113 Binary Frame Codec | `stdlib/http2_frame.ydv` | **DONE** (codec) | `http` | HPACK header compression + multiplexed stream state machine |
| **ECO-08** | Database Storage | `stdlib/db_native.ydv` | **DONE** (bounded key-row) | None | Full SQL query engine & PostgreSQL/MySQL/SQLite wire clients |
| **ECO-09** | GPU / CUDA / MPS (`M124.14`) | `stdlib/gpu_accel.ydv`, `stdlib/quantum_neutral.ydv` | **PARTIAL** | Hardware | NVIDIA CUDA hardware (`nvidia-smi=False`), physical QPU (`is_hardware_qpu=0`) |
| **ECO-10** | Debugger (`M124.10`) | `tools/qadav_dbg.ydv` | **PARTIAL** | OS/SIP | macOS `GETREGS`/`PEEKDATA` restricted by SIP |
| **ECO-11** | Package Manager & Auto Discovery | `tools/qpk_cli.ydv`, `tools/qyn_cli.ydv` | **DONE** (core) | None | Direct `qadav.pkg` `entry` parsing in `qyn_cli build <dir>` |
| **ECO-12** | Single Release Bundle & Docs | `dist/qadav-3.0.0-win64.zip`, `docs/learn/`, `docs/evidence/` | **DONE** | All | Expand `docs/learn/` into full language reference manual |
| **ECO-13** | Unified Transformer-Free QNMF-Native AI Framework (Full 15-Array SHA3-Sealed Checkpoint) | `stdlib/qnmf_framework.ydv`, `tests/test_qnmf_framework.ydv` | **DONE** | `qnmf_v8`, `patents_ext`, `gpu_accel` | Add streaming/batch dataset loaders & Vulkan compute training kernels |
