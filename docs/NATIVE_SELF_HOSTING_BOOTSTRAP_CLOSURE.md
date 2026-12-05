# Native Self-Hosting Bootstrap Closure Report

**Date:** 2026-12-05  
**Bootstrap Tool:** [tools/qadav_boot.ydv](../tools/qadav_boot.ydv) (pure Qadav, zero PowerShell)

## 1. Stage 0 Seed Disclosure (Honest Status)

- **Stage 0 Binary:** `bootstrap/stage0/qyn_stage0_seed.exe` (`SHA256=99F36A5A1189822ECBFDA6F3320FC35CBB85886D1BE9C073D1FD43D67F00BE36`, `1,155,584` bytes).
- **Is Stage 0 still required?** **YES.** A checked-in precompiled PE32+ seed binary is still required on a clean checkout to compile `tools/qadav_boot.ydv` and Stage 1. Seed-independent bootstrap from zero binary is **NOT CLOSED**.

## 2. Hardened Process & Error Handling (`tools/qadav_boot.ydv`)

- Verifies `CreateProcessA` (`!= 0`), `hp != 0`, `WaitForSingleObject(hp, 60000)` (`WAIT_OBJECT_0=0`, `WAIT_TIMEOUT=258 -> -2`, `WAIT_FAILED -> -3`), `GetExitCodeProcess(hp, ec)` (`!= 0 -> -4`), child exit code `== 0`, and `CloseHandle(hp/ht)`.
- On any stage failure, `_boot_cleanup()` deletes `bin\qyn_stage1.exe`, `bin\qyn_stage2.exe`, `bin\qyn_stage3.exe` and aborts before subsequent stages or installation.
- *(Limitation: `TerminateProcess` is not in Stage 0 KERNEL32 IAT `0..18`, so on `WAIT_TIMEOUT` the bootstrapper closes handles, cleans temp files, and aborts deterministically.)*

## 3. Raw Execution Evidence (`cmd /c`)

- **Stage 0 -> Stage 1:** `bin\qyn_stage1.exe` (`[IR-BACKEND] fns=252`, `1,199,616` bytes, `rc=0`, `WAIT_OBJECT_0`)
- **Stage 1 -> Stage 2:** `bin\qyn_stage2.exe` (`[IR-BACKEND] fns=252`, `1,199,616` bytes, `rc=0`, `WAIT_OBJECT_0`)
- **Stage 2 -> Stage 3:** `bin\qyn_stage3.exe` (`[IR-BACKEND] fns=252`, `1,199,616` bytes, `rc=0`, `WAIT_OBJECT_0`)
- **Byte-for-Byte & FIPS-202 SHA3-256 Match (`Stage1 == Stage2 == Stage3`):**
  - `BOOTSTRAP_STAGE1_EQ_STAGE2_EQ_STAGE3_BYTES:1199616`
  - `BOOTSTRAP_SHA3_W0:687062178481556681`
  - `BOOTSTRAP_SHA3_W1:-4056565076727911876`
  - `BOOTSTRAP_SHA3_W2:7868837343384080965`
  - `BOOTSTRAP_SHA3_W3:-6544435482698713614`
