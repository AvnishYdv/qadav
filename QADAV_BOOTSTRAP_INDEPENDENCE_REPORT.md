# Qadav Bootstrap Independence Report

**Toolchain Entrypoint:** `tools/qadav_boot.ydv` (`bin/qadav_boot.exe`, `57,344 B`, ASLR `0x8160`)
**External Core Dependencies:** `EXT_CORE_FILES=0` (`0` C, C++, Go, Python, Rust, or PowerShell files in `compiler/`, `stdlib/`, `tools/`, `internal/`, `.github/`)

## Verified 3-Stage Fixed-Point Results (Stage 6 Final Gate)

### 1. Stage0-Independent Self-Hosting (`bin\qadav_boot.exe --self-host`)
- **Command:** `.\bin\qadav_boot.exe --self-host`
- **Exit Code:** `0` (`BOOTSTRAP_MODE:STAGE0_INDEPENDENT`, `BOOTSTRAP_SEED_USED:NONE`)
- **Compiled Functions:** `[IR-BACKEND] fns=279` across Stage 1, Stage 2, Stage 3
- **Byte-for-Byte Fixed Point:** `BOOTSTRAP_STAGE1_EQ_STAGE2_EQ_STAGE3_BYTES:1183232`
- **FIPS-202 SHA3-256 Digest:**
  - `BOOTSTRAP_SHA3_W0:220356904413447401`
  - `BOOTSTRAP_SHA3_W1:-1663155306942443750`
  - `BOOTSTRAP_SHA3_W2:-5942455657652345715`
  - `BOOTSTRAP_SHA3_W3:6112046953151717944`

### 2. Recoverable SHA-256-Verified Cold Seed (`bin\qadav_boot.exe --from-seed`)
- **Command:** `.\bin\qadav_boot.exe --from-seed`
- **Exit Code:** `0` (`BOOTSTRAP_MODE:RECOVERABLE_STAGE0_SEED`)
- **Seed Used:** `bootstrap\stage0\qyn_stage0_seed.exe` (`SIZE=1,150,976 B`)
- **Pre-Execution Integrity Check:** Windows CNG (`bcrypt.dll`) SHA-256 + byte-size verified against `bootstrap\stage0\SEED_SHA256.txt` -> `BOOTSTRAP_SEED_SHA256_VERIFIED:1` (`FAIL_SEED_SHA256_MISMATCH` exits `14` before executing any untrusted seed)
- **Fixed-Point Convergence:**
  - `BOOTSTRAP_STAGE1_BYTES:1183232` (`BOOTSTRAP_STAGE1_NE_STAGE2_SEED_DELTA:1` expected from Stage0 seed historical delta)
  - `BOOTSTRAP_STAGE2_EQ_STAGE3_BYTES:1183232`
  - Identical Stage 2/Stage 3 SHA3-256 words matching `--self-host` (`W0=220356904413447401`, etc.)
- **Cleanup:** Temporary `_boot_s*.exe.obj` files cleaned automatically by `_boot_cleanup()`.

## Build & CLI Hardening (`tools/qadav_build.ydv`, `tools/qyn_cli.ydv`)
- `qadav_build.exe` (`39,936 B`, `DLLCHAR=0x8160`): streaming 64KB manifest/source hashing, recursive local `import` invalidation (`_qb_hash_local_imports`), compiler binary hash folding, `--check-only` (no premature cache write), and `--build`.
- `qyn_cli.exe` (`37,376 B`, `DLLCHAR=0x8160`): forwards `-o`, `-I`, `--debug`, `--mem-debug`; cleans `qyn_out.exe.obj`; `doctor` executes live `CreateFileA` toolchain checks.
- Verified by `tests/test_area_bg_build_cli.ydv` (`AREA_BG_BUILD_CLI_PASS`, `BG_RUN=0`) and `tests/test_ecosystem_closure_mission6.ydv` (`E2E_02`, `E2E_03`).
