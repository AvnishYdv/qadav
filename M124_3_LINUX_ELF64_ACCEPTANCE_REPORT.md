# QADAV (.ydv) — M124.3 LINUX ELF64 ACCEPTANCE REPORT

**Branch:** `ecosystem-hardening`  
**Verified Commit:** `0a7e3f3a2cf0020a29fca0abaac1fb2193b7dc71`  
**GitHub Actions Run:** `51588227447` (`emit-cross-platform`: `success`, `verify-linux-elf64`: `success`)  
**Linux Execution Environment:** GitHub Actions `ubuntu-latest` (`Ubuntu 26.04.1 LTS`, x86-64, job `159447673511`)  
**Windows Execution Environment:** Windows 10 AMD64 (local host) & `windows-latest` (`emit-cross-platform`, job `159446837703`)

---

## 1. GitHub Actions `verify-linux-elf64` Raw Verification (`ubuntu-latest`)

### Test A: Minimal ELF64 Hello (`bin/qadav_linux_hello`)
1. **Source implementation:** `tests/emit_cross_bins.ydv` + `internal/qadav_native/elf_emitter.ydv` (`elf_emit_sys_exit_stub(..., 42)`).
2. **Test command:**
   ```bash
   file bin/qadav_linux_hello
   readelf -h bin/qadav_linux_hello
   chmod +x bin/qadav_linux_hello && ./bin/qadav_linux_hello
   ```
3. **Actual output:**
   ```text
   bin/qadav_linux_hello: ELF 64-bit LSB executable, x86-64, version 1 (SYSV), statically linked, no section header
   ELF Header:
     Class:                             ELF64
     Type:                              EXEC (Executable file)
     Machine:                           Advanced Micro Devices X86-64
     Entry point address:               0x401000
     Number of program headers:         1
   Linux ELF64 hello exit code: 42
   ```
4. **Exit code:** `42` (expected `42`).
5. **Execution environment:** Ubuntu 26.04.1 LTS x86-64 (`verify-linux-elf64`).
6. **Result:** **PASS**

### Test B: Adversarial Linux ELF64 Suite (`bin/qadav_linux_m124_3`)
1. **Source implementation:**
   - `tests/test_m124_3_linux_elf64.ydv` (8 adversarial checks)
   - `compiler/qyn_native.ydv` (`--target linux-x64`, `target_abi=1` across all 10 `IRModule`s, `__rt_slab_alloc` -> `VirtualAlloc`, 21-byte Linux `_start` stub)
   - `compiler/qyn_regalloc.ydv` (`is_sysv_clob` excluding caller-saved `RSI`/`RDI` across calls when `target_abi=1`)
   - `compiler/qyn_linker.ydv` (`elf_link_raw` static `ET_EXEC` ELF64 linker + syscall trampolines)
2. **Test command:**
   ```cmd
   bin\qyn_native.exe tests\test_m124_3_linux_elf64.ydv -I stdlib -I internal\qadav_native --target linux-x64 --ir-backend -o bin\qadav_linux_m124_3
   ```
   followed on Ubuntu by:
   ```bash
   file bin/qadav_linux_m124_3
   readelf -h bin/qadav_linux_m124_3
   readelf -l bin/qadav_linux_m124_3
   chmod +x bin/qadav_linux_m124_3 && ./bin/qadav_linux_m124_3
   ```
3. **Actual output:**
   ```text
   bin/qadav_linux_m124_3: ELF 64-bit LSB executable, x86-64, version 1 (SYSV), statically linked, no section header
   Entry point 0x40d9e4
   Program Headers:
     LOAD 0x0000000000001000 0x0000000000401000 0x0000000000401000 FileSiz 0x000000000000cb53 R E 0x1000
     LOAD 0x000000000000e000 0x000000000040e000 0x000000000040e000 FileSiz 0x0000000000000228 R   0x1000
     LOAD 0x000000000000f000 0x000000000040f000 0x000000000040f000 FileSiz 0x0000000000001000 RW  0x1000
   M124_3_LINUX_ELF64_START
   M124_3_ELF64_PASS=8
   /8

   Linux ELF64 M124.3 exit code: 42
   ```
4. **Exit code:** `42` (expected `42`).
5. **Execution environment:** Ubuntu 26.04.1 LTS x86-64 (`verify-linux-elf64`).
6. **Result:** **PASS** (`8/8` checks passed on real Linux)

---

## 2. Adversarial Linux Runtime Coverage Breakdown (`test_m124_3_linux_elf64.ydv`)

All 8 checks executed natively inside `./bin/qadav_linux_m124_3` on Ubuntu 26.04.1 LTS:
- **Check 1 (Hello World + Stdlib `text_equals`):** `emit "M124_3_LINUX_ELF64_START\n"` + `text_equals("qadav-elf64", "qadav-elf64")` -> **PASS**
- **Check 2 (7-arg mixed INT64/FLOAT64 System V ABI):** `mix_abi(10, 1.5, 20, 2.5, 3, 4, 5) == 46` -> **PASS**
- **Check 3 (Stack-passed arguments + GPR/XMM preservation):** `stack_args_i64(1..9) == 285` (6 GPRs + 3 stack args), `stack_args_f64(1.0..10.0) == 55.0` (8 XMMs + 2 stack args), `clobber_regs(5, 3.0) == 21`, `g0/g1/g2` & `x0+x1` preserved -> **PASS**
- **Check 4 (Nested closures & HOF):** `fn_mul` + `fn_nest` + `apply_hof` -> `to_i64(fn_nest(4.0)) == 15` -> **PASS**
- **Check 5 (`ptr_alloc` / `ptr_free`):** `sys_mmap(9)` allocation + `pe_set_u64`/`pe_get_u64 == 987654321` + `sys_munmap(11)` free -> **PASS**
- **Check 6 (File create/write/read/close/delete):** `CreateFileA` -> `WriteFile` -> `CloseHandle` -> `CreateFileA` -> `ReadFile` (`"QDV"`) -> `CloseHandle` -> `DeleteFileA` -> **PASS**
- **Check 7 (Linux syscall error handling):** `CreateFileA("qadav_nonexistent_m124_3_file_xyz.txt", ...)` returns `< 0` (`-ENOENT`) -> **PASS**
- **Check 8 (M124.2 `rt_linux.ydv` & `rt_posix.ydv` integration):** `posix_mmap_anon_flags(1)==34`, `posix_open_flags(1,1)==577`, `posix_wstatus_exit_code(10752)==42`, `rt_linux_int_to_str(-4207)==5` (`"-4207"`) -> **PASS**

---

## 3. Windows API -> Linux Syscall Mapping Proof (No Fake Compatibility)

In `compiler/qyn_regalloc.ydv` (`target_abi == 1`), calls to runtime/OS builtins emit `FF 15 <disp32>` (`call qword ptr [rip + disp32]`) with **System V AMD64 arguments (`RDI, RSI, RDX, RCX, R8, R9`)** and a `REL32` relocation for `sym_id = 2 + slot`. `elf_link_raw` in `compiler/qyn_linker.ydv` resolves each `sym_id` to `.rodata + got_off + slot*8`, which holds the 64-bit virtual address of a Linux x86-64 `syscall` (`0F 05`) trampoline in `.text`:

| Win64 Symbol Name | GOT Slot | Linker Trampoline (`compiler/qyn_linker.ydv`) | Linux Kernel Syscall Executed |
| --- | --- | --- | --- |
| `ExitProcess` | 0 | `_elf_emit_tramp_exit` | `sys_exit(60)` |
| `GetStdHandle` | 1 | `_elf_emit_tramp_stdhandle` | Maps `-11->1`, `-10->0`, `-12->2` |
| `WriteFile` | 2 | `_elf_emit_tramp_rw(..., 1)` | `sys_write(1)` + optional `*written = eax` |
| `VirtualAlloc` | 3 | `_elf_emit_tramp_valloc` | `sys_mmap(9)` (`MAP_PRIVATE\|MAP_ANONYMOUS=34`, returns `0` on `-errno`) |
| `CreateFileA` | 4 | `_elf_emit_tramp_open` | `sys_openat(257)` (`AT_FDCWD=-100`, `O_RDONLY=0`/`577`/`2`) |
| `ReadFile` | 5 | `_elf_emit_tramp_rw(..., 0)` | `sys_read(0)` + optional `*read = eax` |
| `CloseHandle` | 6 | `_elf_emit_tramp_close` | `sys_close(3)` |
| `DeleteFileA` | 8 | `_elf_emit_tramp_unlink` | `sys_unlinkat(263)` (`AT_FDCWD=-100`) |
| `VirtualFree` | 12 | `_elf_emit_tramp_vfree` | `sys_munmap(11)` |
| `QueryPerformanceCounter` | 22 | `_elf_emit_tramp_qpc` | `sys_clock_gettime(228, CLOCK_MONOTONIC)` |
| `QueryPerformanceFrequency` | 23 | `_elf_emit_tramp_qpf` | `1,000,000,000` Hz |
| Unsupported (`CreateProcessA`, Winsock, etc.) | others | `_elf_emit_tramp_enosys` | Returns `-38` (`-ENOSYS`) |

---

## 4. Regression Suite (After Final Edit `0a7e3f3a`)

| Check | Command | Actual Output | Exit Code | Environment | Status |
| --- | --- | --- | --- | --- | --- |
| 3-Stage Bootstrap | `.\bin\qadav_boot.exe` | `BOOTSTRAP_STAGE1_EQ_STAGE2_EQ_STAGE3_BYTES:1603072`, `[OK] Pure-Qadav Stage0-independent 3-stage bootstrap fixed-point verified` | `0` | Windows 10 AMD64 | **PASS** |
| CI-01..CI-11 | `.\bin\qadav_ci_runner.exe` | `[PASS] CI-01` .. `[PASS] CI-11`, `[OK] ALL PURE-QADAV CI GATES PASSED` | `0` | Windows 10 AMD64 | **PASS** |
| Stdlib 12/12 | `.\bin\qadav_stdlib_verify.exe` | `[PASS] ALL 12 STDLIB MODULES VERIFIED NATIVELY` | `0` | Windows 10 AMD64 | **PASS** |
| M123 Closures 12/12 | `.\bin\qyn_native.exe tests\test_m123_closures_adv.ydv --ir-backend` + run | `M123_CLOSURES_ADV_PASS=12/12` | `0` | Windows 10 AMD64 | **PASS** |
| Win64 M124.3 Regression | `.\bin\qyn_native.exe tests\test_m124_3_linux_elf64.ydv -I stdlib -I internal\qadav_native --ir-backend` + run | `M124_3_LINUX_ELF64_START`, `M124_3_ELF64_PASS=8/8` | `42` | Windows 10 AMD64 | **PASS** |
| Core Purity | `Get-ChildItem ... *.c,*.cpp,*.h,*.go,*.py,*.rs,*.ps1` | `EXT_CORE_FILES=0` | `0` | Windows 10 AMD64 | **PASS** |

---

## 5. Honest Scope Boundaries & Platform Acceptance

- **M124.3 Linux ELF64 (Static `ET_EXEC`):** **COMPLETE & ACCEPTED** (verified via real execution on Ubuntu 26.04.1 LTS in GitHub Actions `verify-linux-elf64`, exit code `42`, `8/8` adversarial checks).
- **M124.2 Linux Native Runtime:** **ACCEPTED FOR SYSCALL-BACKED PRIMITIVES** (`sys_write`, `sys_read`, `sys_openat`, `sys_close`, `sys_unlinkat`, `sys_mmap`, `sys_munmap`, `sys_exit`, `rt_linux.ydv`, `rt_posix.ydv` executed on real Linux); **process-spawn (`fork`/`execve`) remains BLOCKED / NOT IMPLEMENTED**.
- **Dynamic ELF64 Linking (`PT_INTERP`, `PT_DYNAMIC`, `ET_DYN`):** **NOT IMPLEMENTED** (not claimed).
- **Linux Native Self-Hosting / Bootstrap:** **BLOCKED / NOT IMPLEMENTED** (compiler executable targets Win64 and cross-compiles to Linux ELF64).
- **macOS (`verify-macos-macho64`):** **FAIL / SEPARATE TARGET** (not part of M124.3; separate acceptance required).
- **Legacy `native-bootstrap-and-test` Step 6:** Pre-existing N1-era test failures in 7 legacy tests (`test_area_bg_build_cli.ydv`, `test_area_c_stdlib_hardening.ydv`, `test_area_de_lsp_dbg.ydv`, `test_semver.ydv`, `test_p9_breakthrough.ydv`, `test_stdlib_audit_mission3.ydv`, `test_ecosystem_closure_mission6.ydv`) remain outside M124.3.
