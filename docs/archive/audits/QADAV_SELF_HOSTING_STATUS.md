# Qadav Self-Hosting & Bootstrap Status

**Branch:** `ecosystem-hardening` (re-verified post-remediation)  
**Bootstrap Entrypoint:** `tools/qadav_boot.ydv` -> `bin/qadav_boot.exe` (`57,344 B`, ASLR `0x8160`)  
**Seed Binary:** `bootstrap/stage0/qyn_stage0_seed.exe` (`1,150,976 B`, SHA-256 `0D587C22B41BF46F45AC35B8A7E3A60C171F8EBDC4C7316FD39F9B788A7243EE` verified against `bootstrap/stage0/SEED_SHA256.txt`)  

## Live Verified 3-Stage Fixed-Point Measurements

1. **Stage0-Independent Self-Hosting (`.\bin\qadav_boot.exe --self-host`):**
   - `BOOTSTRAP_MODE:STAGE0_INDEPENDENT`, `BOOTSTRAP_SEED_USED:NONE`
   - `BOOTSTRAP_STAGE1_EQ_STAGE2_EQ_STAGE3_BYTES:1185792` (`[IR-BACKEND] fns=279` on all 3 stages)
   - `BOOTSTRAP_SHA3_W0:2212381742745422080`
   - `BOOTSTRAP_SHA3_W1:-4398316182654216223`
   - `BOOTSTRAP_SHA3_W2:5247073308382521744`
   - `BOOTSTRAP_SHA3_W3:-4191471315601139456`
   - Exit Code: **`0`**
2. **Recoverable Cold-Start Seed (`.\bin\qadav_boot.exe --from-seed`):**
   - `BOOTSTRAP_SEED_SHA256_VERIFIED:1`
   - `BOOTSTRAP_STAGE1_BYTES:1185792` (`BOOTSTRAP_STAGE1_NE_STAGE2_SEED_DELTA:1` expected from historical `Stage0` seed delta)
   - `BOOTSTRAP_STAGE2_EQ_STAGE3_BYTES:1185792` (exact match to `--self-host` SHA3-256 words)
   - Exit Code: **`0`** (also reproduced inside a clean `git clone` with empty `bin/`)
3. **Host Scope Caveat:** Self-hosting bootstrap is verified on Windows x64 (`Win32 PE32+`); Linux and macOS self-hosting await real ELF64/Mach-O compiler backends (`REM-02`).
