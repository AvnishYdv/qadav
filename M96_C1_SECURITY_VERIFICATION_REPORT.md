# M96-C1 Security Verification Report

**Tested Commit:** `def6805bea9b004396a077713fc5affe62d1dbcd`  
**Date & Environment:** 2026-12-02, Windows 10/11 x64  

## 1. Bootstrap Security & Failure-Mode Matrix

| Test Case | Command / Condition | Expected Behavior | Observed Result | Status |
|---|---|---|---|---|
| **Normal Bootstrap** | `scripts/bootstrap.ps1` | Verify Stage 0, run S1->S2->S3, install `bin/qyn_native.exe` | `RC=0`, `Stage1==Stage2==Stage3` (`3E66AB39...`) | **PASS** |
| **Repeated Bootstrap** | Second sequential `scripts/bootstrap.ps1` run | Deterministic overwrite, identical SHA-256 | `RC=0`, `3E66AB39...` | **PASS** |
| **Missing Seed Binary** | `-SeedPath tmp_sec_boot\missing.exe -SkipInstall` | Abort before execution | `BOOTSTRAP_ERROR(11)`, `RC=1` | **PASS** |
| **Corrupted Seed Binary** | Flip byte 100 in `corrupt.exe` | Abort on SHA-256 mismatch | `BOOTSTRAP_ERROR(13)`, `RC=-1` | **PASS** |
| **Incorrect Manifest Hash** | All-zero `SHA256` in `bad_manifest.txt` | Abort on SHA-256 mismatch | `BOOTSTRAP_ERROR(13)`, `RC=-1` | **PASS** |
| **Stale Partial Artifacts** | Pre-seed `stage1.exe` (3B) & `stage3.exe` (3B) in `WorkDir` | Clean `WorkDir` first, rebuild cleanly | `RC=0`, `Stage1==Stage2==Stage3` (`530,944 B`) | **PASS** |
| **Atomic Install** | Copy `stage3.exe` -> `qyn_native.exe.tmp` -> `Move-Item` + post-install hash check | No partial `bin/qyn_native.exe` on failure | Verified in `scripts/bootstrap.ps1` | **PASS** |

## 2. CI & Linker Security
- `.github/workflows/ci.yml` uses pure-native `git` checkout (no unpinned third-party checkout actions) and runs `scripts/bootstrap.ps1` without weakening any security or `code=24`/`code=19`/`-2` stack checks.

**Status:** **PASS**
