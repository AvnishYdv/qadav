# QADAV NATIVE AI ECOSYSTEM REPORT

- **Modules:** `stdlib/ai_ir.ydv`, `stdlib/nn_native.ydv`, `stdlib/qnmf_v8.ydv`, `stdlib/transformer_native.ydv`, `stdlib/gpu_accel.ydv`, `internal/qadav_native/vulkan_gpu.ydv`, `stdlib/quantum_neutral.ydv`
- **Hardware Probe (`gpu_probe_caps`):** `cuda=0` (no NVIDIA GPU on host), `vulkan=1` (`Intel(R) HD Graphics 520`, `1.3.215`), `avx2=1`, `active=2` (Vulkan) with CPU AVX2 fallback.

## Verified AI Projects
1. **Project A (`examples/ecosystem_projects/proj_a_native_ai.ydv`):**
   - Command: `.\bin\qyn_cli.exe build examples\ecosystem_projects\proj_a_native_ai.ydv -o bin\proj_a_native_ai.exe; .\bin\proj_a_native_ai.exe`
   - Output: `PROJA_HW_CAPS cuda=0 vulkan=1 avx2=1 active=2`, `PROJA_LOSS_START_M=533 LOSS_END_M=0 CKPT_SV=0 CKPT_LD=0 RELOAD_VAL_ACC=4/4`, `A_RUN=0`.
2. **Project B (`examples/ecosystem_projects/proj_b_transformer.ydv`):**
   - Output: `PROJB_TF_PARAMS=1688 LOSS0_M=2486 LOSS1_M=1854 ACC=12/16 TRAIN_US=29502`, `B_RC=0`.
3. **Project C (`examples/ecosystem_projects/proj_c_qnmf.ydv`):**
   - Output: `PROJC_QV8_PARAMS=2288 LOSS0_M=2524 LOSS1_M=307 ACC=14/16 TRAIN_US=29783`, `C_RC=0`.
4. **Project F (`examples/ecosystem_projects/proj_f_ai_web_deploy.ydv`):**
   - Live HTTP inference on `127.0.0.1:18082`: `/health` → `{"status":"ok","model":"QnmfV8","params":2288,"hw_backend":2}`, `/predict?token=3` → `{"input_token":3,"predicted_next":4,"top_logit_m":8599}`.
