$ErrorActionPreference = "Stop"
.\bin\qadav_ci_runner.exe
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
.\bin\qadav_boot.exe
if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
.\bin\qyn_cli.exe build examples\ecosystem_projects\proj_a_native_ai.ydv -o bin\proj_a_native_ai.exe; .\bin\proj_a_native_ai.exe
.\bin\qyn_cli.exe build examples\ecosystem_projects\proj_b_transformer.ydv -o bin\proj_b_transformer.exe; .\bin\proj_b_transformer.exe
.\bin\qyn_cli.exe build examples\ecosystem_projects\proj_c_qnmf.ydv -o bin\proj_c_qnmf.exe; .\bin\proj_c_qnmf.exe
.\bin\qyn_cli.exe build examples\ecosystem_projects\proj_de_secure_db.ydv -o bin\proj_de_secure_db.exe; .\bin\proj_de_secure_db.exe
.\bin\qyn_cli.exe build tests\test_ai_reliability.ydv -o bin\test_ai_reliability.exe; .\bin\test_ai_reliability.exe
Write-Output "REPRODUCE_ALL_COMPLETE"
