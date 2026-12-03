# M109 QNMF Checkpoint Security Report

- **Implementation (`stdlib/qnmf_lowcost.ydv`):**
  - Hardened 32-byte header: `+0..3` magic (`"Q8PM"` = `1364085841`), `+4..7` version (`1`), `+8..15` `dim` (`1..4096`), `+16..23` `num_slots` (`1..1024`), `+24..31` FNV-1a 64-bit corruption-detection checksum.
  - Strictly classified FNV-1a as a **non-cryptographic corruption-detection checksum** (not cryptographic authentication).
  - Validated `ReadFile`/`WriteFile` status and byte counts, bounds (`1 <= dim <= 4096`, `1 <= num_slots <= 1024`, `need <= 1048576`), exact file size (`got == need`, rejecting both truncated and trailing-byte files), and positive-finite scale validation (`0.0 < scale < 1e12`).
- **Verification (`scripts/test_m109_selfhost_gc_qnmf.ps1`):**
  - `CKPT_SEC_ALL_10_CASES_REJECTED bytes=1088`: verified missing file (`-1`), bad magic (`-2`), empty/truncated/trailing-bytes (`-3`), tampered payload (`-4`), unsupported version (`-5`), out-of-bounds dim/slots (`-6`), and invalid zero scale with valid recomputed checksum (`-7`), while preserving previously loaded valid model non-destructively.
