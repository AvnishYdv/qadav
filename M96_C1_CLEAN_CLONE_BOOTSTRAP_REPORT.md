# M96-C1 Clean-Clone Bootstrap Report

**Tested Commit:** `def6805bea9b004396a077713fc5affe62d1dbcd`  
**Date & Environment:** 2026-12-02, Windows 10/11 x64  
**Clean Clone Path:** `C:\Users\avnis\Downloads\Qadav_clean_clone` (created via `git clone --no-hardlinks . C:\Users\avnis\Downloads\Qadav_clean_clone`, deleted after verification)  

## 1. Pre-Bootstrap Cleanliness Check
- `CLEAN_CLONE_COMMIT=def6805bea9b004396a077713fc5affe62d1dbcd`
- `PRE_EXISTING_BIN_QYN_NATIVE=False` (no pre-existing `bin/qyn_native.exe` present).

## 2. Clean-Clone Bootstrap Execution
- **Command:** `powershell -ExecutionPolicy Bypass -File scripts/bootstrap.ps1`
- **Stage 0 Verified:** `SHA256=3E66AB39C91A89941216BD5D310C0728246E36530780D1F4ACCFAFB87D5EB515` (`530,944` bytes)
- **Stage 1:** `SHA256=3E66AB39C91A89941216BD5D310C0728246E36530780D1F4ACCFAFB87D5EB515` (`530,944 B`, `1267.07 ms`)
- **Stage 2:** `SHA256=3E66AB39C91A89941216BD5D310C0728246E36530780D1F4ACCFAFB87D5EB515` (`530,944 B`, `589.85 ms`)
- **Stage 3:** `SHA256=3E66AB39C91A89941216BD5D310C0728246E36530780D1F4ACCFAFB87D5EB515` (`530,944 B`, `593.56 ms`)
- **Installed Output:** `bin\qyn_native.exe` (`SHA256=3E66AB39C91A89941216BD5D310C0728246E36530780D1F4ACCFAFB87D5EB515`, `BOOTSTRAP_RC=0`)
- **Raw Log Reference:** `task-74448` output (`steps/74448/output.txt`).

**Status:** **PASS**  
**Known Limitations:** Requires Windows x64 host + PowerShell for orchestration (`scripts/bootstrap.ps1`).
