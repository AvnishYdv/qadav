# M96 Bootstrap Verification

**Milestone:** M96  
**Compiler Source:** `compiler/qyn_native.ydv` (self-hosting `qyn_ir`, `qyn_regalloc`, `qyn_linker`, `qyn_incremental`)  

## 1. 3-Stage Fixed-Point Bootstrap Results
Executed on Windows 10/11 x64 (`bin/qyn_native.exe` -> `s1.exe` -> `s2.exe` -> `s3.exe`):
- **Stage 1 SHA256:** `3E66AB39C91A89941216BD5D310C0728246E36530780D1F4ACCFAFB87D5EB515`
- **Stage 2 SHA256:** `3E66AB39C91A89941216BD5D310C0728246E36530780D1F4ACCFAFB87D5EB515`
- **Stage 3 SHA256:** `3E66AB39C91A89941216BD5D310C0728246E36530780D1F4ACCFAFB87D5EB515`
- **Fixed-Point Match (`Stage1 == Stage2 == Stage3`):** **`True`**
- **Total 3-Stage Bootstrap Wall Time:** `2,215.72 ms` (`~2.22 s`)
- **Binary Size:** `530,944` bytes (`bin/qyn_native.exe`)
