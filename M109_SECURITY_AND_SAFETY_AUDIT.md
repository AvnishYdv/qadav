# M109 Security and Safety Audit

- **Memory Safety (`stdlib/automem.ydv`):**
  - `VirtualFree(..., 0, 32768)` genuinely unmaps freed payloads; out-of-band descriptor table traps UAF, Double-Free, OOB, and OOM (`M107-D`).
  - General-purpose cyclic GC (`am_link`, `am_unlink`, `am_gc_collect`) reclaims unreachable cycles and clears dead edges to prevent handle-reuse aliasing (`M109-D`).
- **Checkpoint Integrity (`stdlib/qnmf_lowcost.ydv`):**
  - Magic (`"Q8PM"`), version (`1`), `dim`/`num_slots` bounds (`1..4096`, `1..1024`), exact byte-length check (rejecting truncated & trailing bytes), positive-finite scale validation (`0 < s < 1e12`), `ReadFile`/`WriteFile` checks, and non-destructive load on error (`M109-E`: 10/10 cases rejected).
  - **Cryptographic Classification:** FNV-1a is strictly documented as a **non-cryptographic corruption-detection checksum**; NIST FIPS-202 SHA3-256 (`stdlib/sha3.ydv`) is preserved for cryptographic hashing (`7/7` KAT).
- **Compiler Safety:** Short-circuiting `∧`/`∨` prevents null-pointer dereferences; reentrant `avs_stack` prevents call-arg buffer aliasing.
