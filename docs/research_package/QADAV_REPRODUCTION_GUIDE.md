# QADAV REPRODUCTION GUIDE

Run from repository root (`c:\Users\avnis\Downloads\Qadav`) on Windows 10/11 x64:

```powershell
# 1. Full pure-Qadav CI & regression suite
.\bin\qadav_ci_runner.exe

# 2. Stage0-independent 3-stage self-hosting bootstrap
.\bin\qadav_boot.exe

# 3. Real Ecosystem Projects (A-F)
.\bin\qyn_cli.exe build examples\ecosystem_projects\proj_a_native_ai.ydv -o bin\proj_a_native_ai.exe; .\bin\proj_a_native_ai.exe
.\bin\qyn_cli.exe build examples\ecosystem_projects\proj_b_transformer.ydv -o bin\proj_b_transformer.exe; .\bin\proj_b_transformer.exe
.\bin\qyn_cli.exe build examples\ecosystem_projects\proj_c_qnmf.ydv -o bin\proj_c_qnmf.exe; .\bin\proj_c_qnmf.exe
.\bin\qyn_cli.exe build examples\ecosystem_projects\proj_de_secure_db.ydv -o bin\proj_de_secure_db.exe; .\bin\proj_de_secure_db.exe

# 4. QNMF-v8, Fair 5-Seed Eval, AI Reliability, 25 Innovations, MPS & Vulkan
.\bin\qyn_native.exe tests\qnmf_v8_eval.ydv -o bin\qnmf_v8_eval.exe --ir-backend; .\bin\qnmf_v8_eval.exe
.\bin\qyn_native.exe tests\test_m124_12_fair_eval.ydv -o bin\fair_eval.exe --ir-backend; .\bin\fair_eval.exe
.\bin\qyn_cli.exe build tests\test_ai_reliability.ydv -o bin\test_ai_reliability.exe; .\bin\test_ai_reliability.exe
.\bin\qyn_native.exe tests\test_25_patents_full.ydv -o bin\test_p25.exe --ir-backend; .\bin\test_p25.exe
.\bin\qyn_native.exe tests\test_m124_14_mps_verify.ydv -o bin\mps_verify.exe --ir-backend; .\bin\mps_verify.exe
.\bin\qyn_native.exe tests\test_vulkan_spirv.ydv -o bin\vulkan_spirv.exe --ir-backend; .\bin\vulkan_spirv.exe

# 5. Automated reproduction script
powershell -ExecutionPolicy Bypass -File docs\research_package\reproduce_all.ps1
```
