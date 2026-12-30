# QADAV NATIVE AI ECOSYSTEM REPORT

- **Modules:** `stdlib/ai_ir.ydv`, `stdlib/nn_native.ydv`, `stdlib/qnmf_v8.ydv`, `stdlib/transformer_native.ydv`, `stdlib/gpu_accel.ydv`, `internal/qadav_native/vulkan_gpu.ydv`, `stdlib/quantum_neutral.ydv`
- **Hardware Probe (`gpu_probe_caps`):** `cuda=0` (no NVIDIA GPU on host, `nvidia-smi=False`), `vulkan=1` (`Intel(R) HD Graphics 520`, `1.3.215`), `avx2=1`, `active=2` (Vulkan) with CPU AVX2 fallback.

## Verified AI Projects
1. **Project A (`examples/ecosystem_projects/proj_a_native_ai.ydv`):**
   - Command: `.\bin\qyn_cli.exe build examples\ecosystem_projects\proj_a_native_ai.ydv -o bin\proj_a_native_ai.exe; .\bin\proj_a_native_ai.exe`
   - Output: `PROJA_HW_CAPS cuda=0 vulkan=1 avx2=1 active=2`, `PROJA_64_LOSS_START_M=236 LOSS_END_M=41 CKPT_PARITY=1 ACC=64/64`, `A_RC=0`.
2. **Project B (`examples/ecosystem_projects/proj_b_transformer.ydv`):**
   - Command: `.\bin\qyn_cli.exe build examples\ecosystem_projects\proj_b_transformer.ydv -o bin\proj_b_transformer.exe; .\bin\proj_b_transformer.exe`
   - Output: `PROJB_TF_PARAMS=1688 LOSS0_M=2486 LOSS1_M=1854 ACC=12/16 TRAIN_US=28693`, `B_RC=0`.
3. **Project C (`examples/ecosystem_projects/proj_c_qnmf.ydv`):**
   - Command: `.\bin\qyn_cli.exe build examples\ecosystem_projects\proj_c_qnmf.ydv -o bin\proj_c_qnmf.exe; .\bin\proj_c_qnmf.exe`
   - Output: `PROJC_QV8_PARAMS=2288 LOSS0_M=2524 LOSS1_M=307 ACC=14/16 TRAIN_US=28137`, `C_RC=0`.
4. **Project F (`examples/ecosystem_projects/proj_f_ai_web_deploy.ydv`):**
   - Live Bearer-authenticated HTTP inference on `127.0.0.1:18082` (`Authorization: Bearer qadav_sec_300`):
     - Missing/invalid token → `401` `{"error":"unauthorized","hint":"Authorization: Bearer qadav_sec_300 required"}`
     - `/predict?token=3` (authorized) → `{"input_token":3,"predicted_next":4,"top_logit_m":8599}`
     - Out-of-range `/predict?token=99` → `{"error":"token out of range 0..9"}`
     - 8 concurrent requests: `F_CONC_8=8 SAMPLE={"input_token":0,"predicted_next":1,"top_logit_m":11566}`.
