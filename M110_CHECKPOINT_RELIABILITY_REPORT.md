# M110 Checkpoint Reliability Report

- **Hardening (`stdlib/qnmf_lowcost.ydv`):**
  - **Save Path:** Validates `dim` (`1..4096`), `num_slots` (`1..1024`), `bytes_used`, positive-finite scales, and `VirtualAlloc` (`buf`, `tpath`, `bw`); writes and verifies full byte count to `<path>.tmp` first before writing `path`, then cleans `<path>.tmp` (`DeleteFileA`). Failed validation/staging leaves any existing `path` untouched.
  - **Load Path:** Checks `GetFileSize` (`32..1048576`) before `ReadFile`, checks all `VirtualAlloc` results (`-9` OOM with cleanup of prior buffers), magic (`"Q8PM"`), version (`1`), bounds, exact size, positive-finite scales, and FNV-1a corruption-detection checksum (strictly non-cryptographic).
- **Verification:** `CKPT_STAGED_SAFE_OK bytes=1088` (`M110-F`) + `CKPT_SEC_ALL_10_CASES_REJECTED` (`M109-E`).
