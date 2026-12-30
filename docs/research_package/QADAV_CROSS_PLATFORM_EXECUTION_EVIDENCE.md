# QADAV CROSS-PLATFORM EXECUTION EVIDENCE

## 1. GitHub Actions CI Run `52655565561`
- **Commit:** `06abf344d6f7fa299da6df64934fce0186e868f5` (`ecosystem-hardening`)
- **Overall Status:** `completed / success` (`4/4` jobs)
  - `native-bootstrap-and-test` (Windows x64): `completed / success`
  - `emit-cross-platform`: `completed / success`
  - `verify-linux-elf64` (Ubuntu x86-64): `completed / success`
  - `verify-macos-macho64` (macOS x86-64): `completed / success`

## 2. Platform-Specific Scope
- **Windows 10/11 x64:** Directly executed all local suites (`qadav_ci_runner`, `qadav_boot`, Projects A–F, Showcase `7/7`, Vulkan `1.3.215`, Schannel TLS, 30-rep benchmarks).
- **Linux x86-64 & macOS x86-64:** Executed on GitHub Actions runners (`verify-linux-elf64`, `verify-macos-macho64`), not locally on this Windows host.
- **Debugger Limitation (`M124.10 PARTIAL`):** Win64 `.qdbg v2` and Linux `ptrace` pass; macOS is limited to `PT_TRACE_ME + PT_CONTINUE` due to OS/SIP restrictions.
