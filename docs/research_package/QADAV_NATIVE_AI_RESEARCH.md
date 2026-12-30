# QADAV NATIVE AI RESEARCH

## 1. Native AI Stack (`stdlib/`)
- `ai_ir.ydv`, `nn_native.ydv`, `qnmf_v8.ydv`, `transformer_native.ydv`, `tensor_ir.ydv`, `inference_engine.ydv`, `gpu_accel.ydv`.
- Pure `.ydv` implementations with zero Python/C/PyTorch runtime dependencies.

## 2. Verified AI Workloads
1. **Project A (`examples/ecosystem_projects/proj_a_native_ai.ydv`) — 64-Sample 4-Class Quadrant MLP (`2->16->4`, 120 epochs, `lr=0.08`, seed `42`):**
   - Dataset: Deterministic `8x8` grid in `[-1, 1]^2` (`64` samples, 4 balanced quadrant classes).
   - Output: `PROJA_HW_CAPS cuda=0 vulkan=1 avx2=1 active=2`, `PROJA_64_LOSS_START_M=236 LOSS_END_M=41 CKPT_PARITY=1 ACC=64/64`, `A_RC=0`.
   - Checkpoint save/reload parity verified within `0.0001` across all 4 output logits.
2. **Project B (`examples/ecosystem_projects/proj_b_transformer.ydv`) — `NativeTransformer` (`1688` params, 16-sample sequence task):**
   - Output: `PROJB_TF_PARAMS=1688 LOSS0_M=2486 LOSS1_M=1854 ACC=12/16 TRAIN_US=28693`, `B_RC=0`.
3. **Project C (`examples/ecosystem_projects/proj_c_qnmf.ydv`) — `QnmfV8Model` (`2288` params, 16-sample sequence task):**
   - Output: `PROJC_QV8_PARAMS=2288 LOSS0_M=2524 LOSS1_M=307 ACC=14/16 TRAIN_US=28137`, `C_RC=0`.
4. **Project F (`examples/ecosystem_projects/proj_f_ai_web_deploy.ydv`) — Authenticated HTTP Inference Endpoint:**
   - Live `QnmfV8` serving on `127.0.0.1:18082` with `Authorization: Bearer qadav_sec_300`.
5. **QNMF-v8 Deep Evaluation (`tests/qnmf_v8_eval.ydv`):**
   - Finite-difference gradient check: `QV8_FD_15x2_OK=30/30` (`QV8_FD_CHECK=PASS`).
   - Continual retention (`QV8_CONTINUAL_RETENTION=5`), surgical unlearning (`QV8_UNLEARN_REVOKED_RECALL_PCT=0`, `QV8_UNLEARN_PRESERVED_PCT=100`, `QV8_SURGICAL_UNLEARN=PASS`), QERA tamper trap (`QV8_QERA_CLEAN=0`, `QV8_QERA_TAMPER_TRAP=-4`), Q8 quantization parity (`QV8_Q8_PARITY_512=510/512`).
