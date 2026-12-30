# QADAV (.ydv) — M124.2 POSIX RUNTIME & SYSCALL IMPLEMENTATION REPORT

**Branch:** `ecosystem-hardening`  
**Base HEAD:** `43164f1ad1b8851db4b672fdeb26b1ab2b76c726`  
**Host OS:** Windows 10 AMD64 (No WSL distro installed; Docker not installed)  
**Scope:** M124.2 — POSIX Runtime & Syscall Implementation (M124.3 linking/emission intentionally NOT started)

---

## 1. OS Runtime Architecture Separation

Qadav's native runtime layer is explicitly separated into OS-independent, POSIX-common, and OS-specific modules with zero external C/Go/Python/Rust/PowerShell core dependencies (`EXT_CORE_FILES=0`):

1. **OS-Independent Core & Abstraction:**
   - `internal/qadav_native/rt.ydv`: Minimal freestanding string/memory primitives (`rt_strlen`, `rt_memcmp`, `rt_memset`, `rt_memcpy`, `rt_strcmp`).
   - `internal/qadav_native/rt_os.ydv`: Unified OS target descriptors (`os_target_win64()=0`, `os_target_linux_x64()=1`, `os_target_macos_x64()=2`), ABI kind (`0=Win64`, `1=System V AMD64`), shadow-space requirements (`32` bytes for Win64, `0` bytes for Linux/macOS), page size (`4096`), and capability matrix (`os_supports_runtime_cap` for caps `1..6`: `mem_alloc_free`, `mem_protect`, `file_rw`, `process_spawn_wait`, `clock_monotonic`, `exit_code`).

2. **Common POSIX Interface:**
   - `internal/qadav_native/rt_posix.ydv`: Shared memory protection constants (`posix_prot_none/read/write/exec/rw`), normalized error codes (`posix_ok=0`, `posix_err_perm=-1`, `posix_err_noent=-2`, `posix_err_io=-5`, `posix_err_nomem=-12`, `posix_err_acces=-13`, `posix_err_inval=-22`, `posix_err_nosys=-38`), Linux `-errno` normalization (`posix_normalize_linux_ret`), `mmap`/`read`/`write` argument validation (`posix_validate_mmap_args`, `posix_validate_rw`), OS-aware flag translation (`posix_mmap_anon_flags`, `posix_open_flags`), and child process exit-code/signal decoding (`posix_wstatus_exit_code`).

3. **Linux x86-64 Syscall Runtime & Emitters:**
   - `internal/qadav_native/rt_linux.ydv`:
     - Stable Linux x86-64 kernel syscall numbers: `read(0)`, `write(1)`, `close(3)`, `mmap(9)`, `mprotect(10)`, `munmap(11)`, `fork(57)`, `execve(59)`, `exit(60)`, `wait4(61)`, `clock_gettime(228)`, `openat(257)`, `mkdirat(258)`, `unlinkat(263)`.
     - Constants: `linux_at_fdcwd()=-100`, `linux_mmap_flags_anon()=34` (`MAP_PRIVATE | MAP_ANONYMOUS`).
     - Machine-code emitters:
       - `rt_linux_emit_syscall3(buf, p, nr)` -> `B8 <u32 nr> 0F 05 C3` (8 bytes; RDI, RSI, RDX).
       - `rt_linux_emit_syscall6(buf, p, nr)` -> `49 89 CA B8 <u32 nr> 0F 05 C3` (11 bytes; moves `RCX` into `R10` per Linux x86-64 `syscall` ABI).
       - Concrete stub emitters: `exit`, `write`, `read`, `mmap`, `munmap`, `mprotect`, `openat`, `close`, `wait4`.
     - Freestanding integer formatting: `rt_linux_int_to_str(val, buf_ptr)` using `pe_set_byte`.

4. **macOS x86-64 (Darwin / `libSystem.B.dylib`) Runtime Descriptors:**
   - `internal/qadav_native/rt_macos.ydv`:
     - Targets `libSystem.B.dylib` symbols (`rt_macos_libsystem_sym(1..13)`: `_read`, `_write`, `_open`, `_close`, `_mmap`, `_munmap`, `_mprotect`, `_posix_spawn`, `_waitpid`, `_exit`, `_clock_gettime`, `_unlink`, `_mkdir`) rather than unstable raw XNU syscall numbers, and enforces 16-byte RSP alignment (`rt_macos_requires_libsystem()=1`).
     - Darwin-specific flags: `macos_mmap_flags_anon()=4098` (`MAP_PRIVATE | MAP_ANON`), `macos_o_rdonly=0`, `macos_o_wronly=1`, `macos_o_rdwr=2`, `macos_o_creat=512`, `macos_o_trunc=1024`.

5. **Windows Win64 Runtime:**
   - Preserved intact; all Win64 gates remain green.

---

## 2. Host Verification Results (Windows 10 AMD64)

### A. Module Compile-Checks (`--check --ir-backend`)
- `internal/qadav_native/rt_linux.ydv`: **PASS** (`EXIT=0`)
- `internal/qadav_native/rt_macos.ydv`: **PASS** (`EXIT=0`)
- `internal/qadav_native/rt_posix.ydv`: **PASS** (`EXIT=0`)
- `internal/qadav_native/rt_os.ydv`: **PASS** (`EXIT=0`)
- Note: `internal/qadav_native/rt.ydv` uses M10.9N freestanding LLVM-style `declare` syntax and is not compiled standalone via `qyn_native.exe --check` (`EXIT=100`).

### B. M124.2 Runtime Logic & Emitter Test Harness (`$env:TEMP\qadav_m124_2\test_rt_m124_2.ydv`, cleaned up after run)
- `COMP_RC=0` (`[IR-BACKEND] fns=102`), `RUN_RC=0`
- `M124_2_PASS:8` / `M124_2_TOTAL:8`:
  1. `rt_linux_emit_write_stub`: verified `8` bytes (`B8 01 ... 0F 05 C3`).
  2. `rt_linux_emit_mmap_stub`: verified `11` bytes (`49 89 CA B8 09 ... 0F 05 C3`).
  3. `rt_linux_int_to_str(-4207)`: verified `"-4207"` (length `5`).
  4. `posix_mmap_anon_flags` & `posix_open_flags`: verified Linux (`34`, `577`) vs macOS (`4098`, `1537`).
  5. `posix_validate_mmap_args`, `posix_validate_rw`, `posix_normalize_linux_ret`: verified `-22`, `-38`, `-13`.
  6. `posix_wstatus_exit_code`: verified normal exit (`10752 -> 42`) and signal exit (`9 -> 137`).
  7. `rt_os` capability matrix & ABI descriptors: verified Win64 (`abi=0, shadow=32`) vs Linux/macOS (`abi=1, shadow=0, page=4096`).
  8. `rt_macos_libsystem_sym` & flags: verified `4098`, `_mmap`, `_posix_spawn`.

### C. Win64 Regression & 3-Stage Bootstrap
- `.\bin\qadav_boot.exe`: **PASS** (`BOOT_RC=0`, `BOOTSTRAP_STAGE1_EQ_STAGE2_EQ_STAGE3_BYTES:1585152`, SHA3-256 fixed-point verified, `BOOTSTRAP_SEED_USED:NONE`).
- `.\bin\qadav_ci_runner.exe`: **PASS** (`CI_RC=0`, `CI-01..CI-11` all `[PASS]`).
- `.\bin\qadav_stdlib_verify.exe`: **PASS** (`STDLIB_RC=0`, `12/12` modules verified).
- `tests/test_m123_closures_adv.ydv`: **PASS** (`ADV_COMP_RC=0`, `M123_CLOSURES_ADV_PASS=12/12`, `ADV_RUN_RC=0`).
- `EXT_CORE_FILES`: `0`.

---

## 3. Native Linux & macOS Execution Status (Honest Reporting)

| Platform / Check | Status | Reason / Evidence |
| --- | --- | --- |
| Win64 Runtime, Bootstrap, CI-01..CI-11, Stdlib, M123 Closures | **PASS** | Executed natively on Windows 10 AMD64 (`BOOT_RC=0`, `CI_RC=0`, `STDLIB_RC=0`, `ADV_RUN_RC=0`). |
| M124.2 POSIX Module Compilation & Emitter/Logic Tests | **PASS** | Compiled and executed on Windows 10 host (`8/8` checks passed, `RUN_RC=0`). |
| Linux x86-64 Native Runtime Execution | **BLOCKED** | Host is Windows 10 AMD64 with no WSL distribution installed and no Docker installed. Machine-code emission is NOT counted as native runtime PASS. |
| macOS x86-64 Native Runtime Execution | **BLOCKED** | Host is Windows 10 AMD64; no macOS environment is available locally. Machine-code emission is NOT counted as native runtime PASS. |
