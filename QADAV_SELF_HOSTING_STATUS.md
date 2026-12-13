# Qadav Self-Hosting & Bootstrap Status

**Branch:** `ecosystem-closure`  
**Bootstrapper:** `tools/qadav_boot.ydv` (pure Qadav, zero PowerShell, zero external build tools)  
**Compiler Source:** `compiler/qyn_native.ydv` + `compiler/qyn_ir.ydv` + `compiler/qyn_regalloc.ydv` + `compiler/qyn_linker.ydv`

---

## 1. Two Supported Bootstrap Workflows

1. **Stage0-Independent Self-Hosting (`--self-host` / default when `bin/qyn_native.exe` exists):**
   - `bin/qyn_native.exe` compiles `compiler/qyn_native.ydv` -> `Stage1`.
   - `Stage1` compiles `compiler/qyn_native.ydv` -> `Stage2`.
   - `Stage2` compiles `compiler/qyn_native.ydv` -> `Stage3`.
   - Enforces **strict 3-way fixed point**: `size(Stage1) == size(Stage2) == size(Stage3)`, byte-for-byte equality (`Stage1 == Stage2 == Stage3`), and hardware `SHA3-256` equality before installing `Stage3` to `bin/qyn_native.exe`.

2. **Recoverable Cold-Start Bootstrap (`--from-seed` / fallback when `bin/qyn_native.exe` is absent):**
   - `bootstrap/stage0/qyn_stage0_seed.exe` (`1,150,976` bytes, checked in at v2.2.0 `6de226d`) compiles `compiler/qyn_native.ydv` -> `Stage1`.
   - `Stage1` compiles `Stage2` -> `Stage2` compiles `Stage3`.
   - Enforces `Stage2 == Stage3` (identical bytes and `SHA3-256` digest), while honestly logging whether `Stage1` differed from `Stage2` due to historical compiler changes since `Stage0` (`BOOTSTRAP_STAGE1_NE_STAGE2_SEED_DELTA:1`).

---

## 2. Fresh Post-Fix Verification Measurements

### Run A — Cold-Start Seed Sequence (`.github/workflows/ci.yml` parity)
```text
bootstrap\stage0\qyn_stage0_seed.exe tools\qadav_boot.ydv -I internal\qadav_native --ir-backend -o bin\qadav_boot.exe  -> EC=0
bin\qadav_boot.exe --from-seed
  BOOTSTRAP_MODE:RECOVERABLE_STAGE0_SEED
  BOOTSTRAP_SEED_USED:bootstrap\stage0\qyn_stage0_seed.exe
  BOOTSTRAP_STAGE1_BYTES:1165824
  BOOTSTRAP_STAGE2_EQ_STAGE3_BYTES:1165824
  BOOTSTRAP_STAGE1_NE_STAGE2_SEED_DELTA:1
  BOOTSTRAP_SHA3_W0:-6253880992136035351
  BOOTSTRAP_SHA3_W1:-3985509024390849974
  BOOTSTRAP_SHA3_W2:-6047423607316481873
  BOOTSTRAP_SHA3_W3:3925041708092458760
  EC=0
```

### Run B — Stage0-Independent 3-Stage Fixed Point
```text
bin\qyn_native.exe tools\qadav_boot.ydv -I internal\qadav_native --ir-backend -o bin\qadav_boot.exe  -> EC=0
bin\qadav_boot.exe --self-host
  BOOTSTRAP_MODE:STAGE0_INDEPENDENT
  BOOTSTRAP_SEED_USED:NONE
  BOOTSTRAP_STAGE1_EQ_STAGE2_EQ_STAGE3_BYTES:1165824
  BOOTSTRAP_SHA3_W0:-6253880992136035351
  BOOTSTRAP_SHA3_W1:-3985509024390849974
  BOOTSTRAP_SHA3_W2:-6047423607316481873
  BOOTSTRAP_SHA3_W3:3925041708092458760
  [OK] Pure-Qadav Stage0-independent 3-stage bootstrap fixed-point verified (ZERO Stage0 invoked).
  EC=0
```

---

## 3. Observations & Trust Boundary

- Both workflows converged to identical compiler bytes (`1,165,824` B) and identical `SHA3-256` digests (`W0=-6253880992136035351`, `W1=-3985509024390849974`, `W2=-6047423607316481873`, `W3=3925041708092458760`).
- **Remaining Gap:** The host executable `bootstrap/stage0/qyn_stage0_seed.exe` remains at the pre-Mission-6 build (`1,150,976` B, pre-`_start` `ExitProcess` stub) and was intentionally left untouched until a release tag updates the cold-start seed binary. Because `tools/qadav_boot.ydv` now checks `Stage2 == Stage3` under `--from-seed`, CI workflows calling both `--from-seed` and `--self-host` remain compatible.
- **Compiler Architecture:** The Unified IR backend compiles all `277` functions of `compiler/qyn_native.ydv` natively on Win64 without C, Go, Python, Rust, LLVM, or external linkers.
