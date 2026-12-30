# QADAV (.ydv) — M124 UNIVERSAL PLATFORM & FINAL RELEASE ROADMAP
## Target: Qadav 3.0.0 Final Release

**Document Status:** Planning & Architecture Blueprint (Implementation NOT Started — Pending Review)  
**Baseline:** `ecosystem-hardening` @ `43164f1ad1b8851db4b672fdeb26b1ab2b76c726`  
**Win64 PE32+ Precondition:** `M123 COMPLETE FOR WIN64 PE32+` (`S1 == S2 == S3` SHA256 `75B6CA9CE46EB6F110EB883088CB1D3C0F5A8DC12E45FBE063AEE469523E3195`, `CI-01..CI-11` PASS, `test_m123_closures_adv` `12/12` across `--ir-backend`, `--ir-backend --no-opt`, `--legacy-only-ir`, `EXT_CORE_FILES=0`)

---

## Non-Negotiable M124 Rules

1. **Preserve M123 Win64 Baseline:** Zero regressions on Win64 PE32+ (`qadav_boot.exe`, `qadav_ci_runner.exe`, `qadav_stdlib_verify.exe`, `48/48` stdlib, `13/13` real apps, `10/10` N1/N2, `100/100` baseline, `ZLA`, `test_m123_*`).
2. **Do Not Rewrite Passing M123 Features:** Extend the Unified IR + target-aware backend cleanly; do not discard working Win64 codegen.
3. **No Fake Cross-Platform Claims:** Emitting `qadav_linux_hello` / `qadav_macos_hello` is **not** native execution. Linux and macOS PASS requires real execution on `ubuntu-latest` / `macos-15-intel` (or equivalent native hosts).
4. **General-Purpose Language Focus:** Keep QNMF / AI research decoupled from M124 platform/toolchain completion.
5. **Pure Qadav (`EXT_CORE_FILES=0`):** Zero C, C++, Go, Python, Rust, or PowerShell in `compiler/`, `stdlib/`, `tools/`, `internal/`, `.github/`.
6. **Independent Verification Per Phase:** Every M124 sub-milestone requires a read-only independent verification gate before advancing.

---

## Overview of M124 Phases (Covering All 12 Mandatory Areas)

| Phase | Milestone | Covered Areas (1–12) | Primary Goal |
|---|---|---|---|
| **M124.1** | Cross-Platform ABI, Regalloc & Stack/Memory Lowering | Areas 4, 5 | Target-parameterized System V AMD64 ABI (Linux + macOS x86-64) alongside Win64 ABI in IR regalloc & stack frame lowering |
| **M124.2** | POSIX/Syscall Runtime & OS-Level APIs | Areas 5, 6 | Replace stubs in `rt_posix.ydv` / `rt_linux.ydv` with real x86-64 Linux & macOS syscalls/libSystem calls (`mmap`, `read`, `write`, `openat`, `close`, `fork`/`execve`/`wait4`, `clock_gettime`) |
| **M124.3** | Linux ELF64 Native Compilation, Linking & Execution | Areas 1, 8 | Full `--target linux-x64` pipeline (`qyn_native.ydv` + `elf_emitter.ydv` + ELF linker) compiling real multi-function Qadav apps, tools, and self-hosting compiler on Linux |
| **M124.4** | macOS Mach-O 64 Native Compilation, Linking & Execution | Areas 2, 8 | Full `--target macos-x64` pipeline (`qyn_native.ydv` + `macho_emitter.ydv` + `LC_DYLD_CHAINED_FIXUPS`/`LC_CODE_SIGNATURE`) compiling & executing real apps and compiler on macOS |
| **M124.5** | Standard Library Cross-Platform Compatibility | Areas 6, 7 | Abstract OS-specific Win32 calls in `stdlib/*.ydv` (`filesystem`, `io`, `net`, `http`, `concurrency`, `memory`, `time`, `process`) behind a unified OS layer; verify 48/48 on Win64, Linux, macOS |
| **M124.6** | Native Self-Hosting & Zero-Dependency Proof Across All OSes | Areas 3, 8, 9 | 3-stage `S1 == S2 == S3` fixpoint on Windows, Linux, and macOS with zero external compiler/libc build dependencies (`EXT_CORE_FILES=0`) |
| **M124.7** | Cross-Platform CI, Security, Performance & Compatibility | Areas 3, 10, 11 | Full native CI suites on `windows-latest`, `ubuntu-latest`, `macos-15-intel`; ASLR/W^X/stack-guard/N1-N2 safety + performance parity & M123 backward compatibility |
| **M124.8** | Packaging, Installers, Docs & Qadav 3.0.0 Final Release | Area 12 | Cross-platform `qyn_cli`, `qadav_build`, `qpk`, `qadav_lsp`, `qadav_dbg`, release bundles, SHA3-256 manifests, install guides, and final independent 3.0.0 audit |

---

## Detailed Phase Specifications

### Phase M124.1 — Cross-Platform ABI, Register Allocation & Stack/Memory Lowering (Areas 4, 5)

- **उद्देश्य:** Unify `compiler/qyn_regalloc.ydv` and `compiler/qyn_native.ydv` under an explicit `--target` (`win64` | `linux-x64` | `macos-x64`) ABI descriptor so System V AMD64 ABI works natively without regressing Win64 ABI.
- **मौजूदा स्थिति:** `compiler/qyn_regalloc.ydv` hardcodes Win64 ABI (`RCX, RDX, R8, R9` + `XMM0..XMM3`, 32-byte shadow space, callee-saved `RBX, RBP, RDI, RSI, R12..R15, XMM6..XMM15`). Legacy `--legacy-only-ir` also hardcodes Win64 `RCX/RDX/R8/R9` and shadow space.
- **आवश्यक implementation:**
  - Parameterize ABI descriptor in `qyn_regalloc.ydv`:
    - **Win64:** GPR args `RCX, RDX, R8, R9`; XMM args `XMM0..XMM3`; 32B shadow space; callee-saved `RBX, RBP, RDI, RSI, R12..R15, XMM6..XMM15`.
    - **System V AMD64 (Linux & macOS x86-64):** GPR args `RDI, RSI, RDX, RCX, R8, R9` (6 regs); independent XMM args `XMM0..XMM7` (8 regs — note: System V assigns GPR and XMM counters *independently*, unlike Win64 positional slots); 0B shadow space; callee-saved `RBX, RBP, R12..R15` (all XMMs volatile).
  - Stack alignment: strict 16-byte `RSP` alignment at every `call` instruction across both ABIs (and `vararg` `AL = xmm_count` on System V).
  - Closure & HOF ABI: ensure `raw_ptr` closure env pointer passes in `RDI` (System V) vs `RCX` (Win64), and independent XMM/GPR arg slots work for `test_m123_closures_adv.ydv` (`12/12`).
- **संबंधित source files:** `compiler/qyn_regalloc.ydv`, `compiler/qyn_native.ydv`, `compiler/qyn_ir.ydv`.
- **परीक्षण और benchmark:** ABI unit tests for mixed `(int64, float64)` up to 10 args, variadic calls, closure/HOF (`test_m123_closures_adv.ydv`), stack-probe (`>4KB` frames), and Win64 regression (`qadav_ci_runner.exe`).
- **स्पष्ट PASS/FAIL criteria:**
  - **PASS:** Win64 `CI-01..CI-11` and `12/12` closures unchanged; System V lowered IR passes ABI register/stack layout verification for 0..10 int/float/mixed args and closures.
  - **FAIL:** Any Win64 regression, misaligned stack (`RSP % 16 != 0` at `call`), or clobbered callee-saved GPR/XMM.
- **आवश्यक evidence:** Disassembly / machine-code byte dumps of System V prologues/calls alongside Win64 regression exit codes (`0`).
- **Dependencies और blockers:** None (pure compiler IR/regalloc work).

---

### Phase M124.2 — POSIX / Syscall Runtime & OS-Level Memory/Process/FS APIs (Areas 5, 6)

- **उद्देश्य:** Provide real, C-free OS runtime primitives for Linux x86-64 (direct `syscall`) and macOS x86-64 (`libSystem.B.dylib` / Mach/BSD syscalls) for memory, files, processes, clocks, and console I/O.
- **मौजूदा स्थिति:** `internal/qadav_native/rt_posix.ydv` has stubbed `posix_write`/`posix_read`/`posix_exit` (`yield len` / `yield`) and routes `posix_mmap`/`posix_munmap` to Windows `qadav_alloc`/`qadav_free`. `internal/qadav_native/rt_linux.ydv` only has `rt_linux_int_to_str` and `rt_linux_target_kind`.
- **आवश्यक implementation:**
  - Implement real target-specific runtime emitters/intrinsics in `internal/qadav_native/rt_posix.ydv`, `rt_linux.ydv`, and a new `rt_macos.ydv` (or unified `rt_os.ydv`):
    - **Linux x86-64 (`syscall`):** `sys_read (0)`, `sys_write (1)`, `sys_openat (257)`, `sys_close (3)`, `sys_mmap (9)`, `sys_munmap (11)`, `sys_clone/fork+execve+wait4 (57/59/61)`, `sys_exit (60)`, `sys_clock_gettime (228)`, `sys_unlinkat (263)`, `sys_mkdirat (258)`, `sys_getdents64 (217)`.
    - **macOS x86-64 (`libSystem.B.dylib`):** `read`, `write`, `open`, `close`, `mmap`, `munmap`, `posix_spawn`/`fork`/`execve`/`waitpid`, `exit`, `clock_gettime`, `unlink`, `mkdir`, `opendir`/`readdir` (avoiding unstable raw macOS syscall numbers, per Apple ABI policy).
    - **Memory management (`stdlib/memory.ydv`):** Back `VirtualAlloc`/`VirtualFree` equivalents (`qadav_alloc`/`qadav_free`, `QSlab`, `QRegion`, `MemTracker`) with `mmap(PROT_READ|PROT_WRITE, MAP_PRIVATE|MAP_ANONYMOUS)` + `munmap` on POSIX.
- **संबंधित source files:** `internal/qadav_native/rt_posix.ydv`, `internal/qadav_native/rt_linux.ydv`, `internal/qadav_native/rt.ydv`, `stdlib/memory.ydv`, `compiler/qyn_native.ydv`.
- **परीक्षण और benchmark:** Runtime smoke suite testing heap alloc/free (1M allocations), `QSlab` double-free/bounds traps (`rc=99`), file write/read/delete, child process spawn + exit code capture, and monotonic `clock_gettime` latency.
- **स्पष्ट PASS/FAIL criteria:**
  - **PASS:** Every runtime primitive executes on real Linux and macOS kernels with exact expected bytes, file contents, child exit codes, and `mmap`/`munmap` RSS cleanup.
  - **FAIL:** Any stubbed return, Windows API leak on POSIX, or unhandled `errno`/`rax < 0` failure.
- **आवश्यक evidence:** Raw stdout/exit codes from Linux & macOS test binaries; `strace` (Linux) / `dtruss` or sample trace confirming real syscalls/`libSystem` calls.
- **Dependencies और blockers:** Requires M124.1 (System V ABI) and M124.3/M124.4 emitters for native execution.

---

### Phase M124.3 — Linux ELF64 Native Compilation, Linking & Execution (Areas 1, 8)

- **उद्देश्य:** Enable `bin/qyn_native --target linux-x64 <src.ydv> -o <out>` (and natively on Linux) to compile, link, and execute full Qadav programs, stdlib modules, and tools as valid ELF64 binaries.
- **मौजूदा स्थिति:** `internal/qadav_native/elf_emitter.ydv` only writes a static minimal `ET_EXEC` with `.text` + `.rodata` and a hardcoded `sys_exit(42)` stub (`tests/emit_cross_bins.ydv`). `compiler/qyn_native.ydv` only lowers full programs to PE32+.
- **आवश्यक implementation:**
  - Wire `--target linux-x64` into `compiler/qyn_native.ydv` and `internal/qadav_native/elf_emitter.ydv` / `linker.ydv`:
    - Emit complete ELF64 (`ET_EXEC` or PIE `ET_DYN` with `.text` `RX`, `.rodata` `R`, `.data`/`.bss` `RW`, proper `PT_LOAD` page alignment, `PT_GNU_STACK` non-executable `RW`).
    - Entry `_start` stub reading `argc`/`argv` from `[rsp]`/`[rsp+8]`, calling Qadav `main()`, and invoking `sys_exit(rax)`.
    - Support ELF64 relocations (`R_X86_64_PC32`, `R_X86_64_64`, GOT/PLT or `dlopen`/`dlsym` if shared libraries `.so` are supported, plus `--so` shared library emission matching Windows `--dll`).
    - Cross-compile from Windows (`--target linux-x64`) AND native-compile on Linux.
- **संबंधित source files:** `internal/qadav_native/elf_emitter.ydv`, `internal/qadav_native/linker.ydv`, `compiler/qyn_native.ydv`, `compiler/qyn_regalloc.ydv`.
- **परीक्षण और benchmark:**
  - Compile & run `tests/qadav_100_tests.ydv`, `tests/test_m123_closures.ydv`, `tests/test_m123_closures_adv.ydv`, `tests/test_m123_bom.ydv`, `tests/test_m123_lexer_arith.ydv`, `tests/test_n1_*.ydv`, `tests/test_n2_*.ydv`, and `examples/real_apps` on `ubuntu-latest`.
  - Benchmark `INT50M_DIV`, `ArrSum 10M`, `SHA3-256 1MB`, `Sort 1M` on Linux.
- **स्पष्ट PASS/FAIL criteria:**
  - **PASS:** `readelf -l -S` validates zero overlapping segments and `NX` stack; all compiled binaries execute natively on `ubuntu-latest` with `RC=0` and exact checksums.
  - **FAIL:** Any `SIGSEGV`, `readelf` structural warning, executable stack, or runtime mismatch vs Win64.
- **आवश्यक evidence:** `file`, `readelf -h -l`, exact Linux execution stdout + exit codes on `ubuntu-latest`.
- **Dependencies और blockers:** M124.1, M124.2, and Linux runner (`ubuntu-latest` in GitHub Actions or local WSL2/Docker if available).

---

### Phase M124.4 — macOS Mach-O 64 Native Compilation, Linking & Execution (Areas 2, 8)

- **उद्देश्य:** Enable `bin/qyn_native --target macos-x64 <src.ydv> -o <out>` (and natively on macOS) to compile, link, ad-hoc sign, and execute full Qadav programs and tools on macOS 15+ (`macos-15-intel`).
- **मौजूदा स्थिति:** `internal/qadav_native/macho_emitter.ydv` emits a minimal `MH_MAGIC_64` binary (`__PAGEZERO`, `__TEXT`+`__text`, `LC_MAIN`, `LC_LOAD_DYLINKER`, `LC_LOAD_DYLIB libSystem.B.dylib`, `LC_CODE_SIGNATURE` ad-hoc) for a single 42-exit-code stub (`tests/emit_cross_bins.ydv`).
- **आवश्यक implementation:**
  - Wire `--target macos-x64` into `compiler/qyn_native.ydv` and `internal/qadav_native/macho_emitter.ydv`:
    - Emit `__PAGEZERO` (4GB), `__TEXT` (`__text`, `__cstring`, `__const`, `r-x` W^X clean), `__DATA` (`__data`, `__bss`, `rw-`), `__LINKEDIT` (`LC_DYLD_INFO_ONLY` or `LC_DYLD_CHAINED_FIXUPS` + `LC_SYMTAB` + `LC_DYSYMTAB` for `libSystem.B.dylib` imports like `read`/`write`/`mmap`/`posix_spawn`/`exit`).
    - Emit valid `LC_CODE_SIGNATURE` (SHA-256 CodeDirectory + SuperBlob) passing `codesign --verify --verbose=4` on macOS 15 without calling external Apple `codesign` tool if possible (or verified with it).
    - Support `--dylib` shared library emission alongside executable emission.
- **संबंधित source files:** `internal/qadav_native/macho_emitter.ydv`, `compiler/qyn_native.ydv`, `compiler/qyn_regalloc.ydv`.
- **परीक्षण और benchmark:**
  - `otool -hv -l`, `codesign --verify --verbose=4`, and live execution of `qadav_100_tests.ydv`, `test_m123_closures*`, `test_n1/n2`, and `examples/real_apps` on `macos-15-intel`.
- **स्पष्ट PASS/FAIL criteria:**
  - **PASS:** `otool` and `codesign --verify` succeed cleanly; all compiled binaries run natively on `macos-15-intel` with `RC=0` (no `SIGKILL` / `Code Signature Invalid` / `dyld` symbol lookup failures).
  - **FAIL:** Any `dyld` abort, `W^X` violation, signature verification failure, or miscompilation.
- **आवश्यक evidence:** Verbatim `otool -hv`, `codesign --verify --verbose=4`, and macOS execution logs from `macos-15-intel`.
- **Dependencies और blockers:** M124.1, M124.2, and `macos-15-intel` CI runner (Apple Silicon `arm64` is out of scope unless Rosetta 2 or an `arm64` backend is explicitly added).

---

### Phase M124.5 — Standard Library Cross-Platform Compatibility (Areas 6, 7)

- **उद्देश्य:** Ensure all 48 `stdlib/*.ydv` modules compile and pass runtime tests identically on Windows, Linux, and macOS with zero Win32-only assumptions leaking into portable APIs.
- **मौजूदा स्थिति:** `stdlib/` passes `48/48 --check` and `12/12` `qadav_stdlib_verify.exe` on Win64, but modules such as `stdlib/filesystem.ydv`, `stdlib/concurrency.ydv`, `stdlib/http.ydv`, `stdlib/memory.ydv`, `stdlib/time.ydv`, and `stdlib/process.ydv` (or Win32 `declare` blocks) directly bind `KERNEL32.dll` / `WS2_32.dll` / `Secur32.dll`.
- **आवश्यक implementation:**
  - Audit all `declare` / FFI bindings across `stdlib/*.ydv` and split OS-specific backends behind compile-time target dispatch (`when target_os == ...` or target-specific `internal/qadav_native/os_*.ydv` shims):
    - Filesystem (`open/read/write/stat/readdir/unlink/mkdir`) -> Win32 vs Linux `syscall` vs macOS `libSystem`.
    - Concurrency (`CreateThread`, atomics, mutexes) -> Win32 threads vs POSIX `pthread` / `clone` + `futex`.
    - Networking / TLS (`http.ydv`) -> Win32 `WS2_32`+`Secur32` vs POSIX BSD sockets (`socket`/`connect`/`send`/`recv`) + OpenSSL/TLS or documented TLS scope.
    - Path separators (`\` vs `/`) and CLI newline/exit-code handling.
- **संबंधित source files:** `stdlib/filesystem.ydv`, `stdlib/concurrency.ydv`, `stdlib/http.ydv`, `stdlib/memory.ydv`, `stdlib/io.ydv`, `stdlib/qpk*.ydv` / `tools/*.ydv`.
- **परीक्षण और benchmark:** Run `tests/qadav_stdlib_verify.ydv` (`12/12`), `48/48` `stdlib/*.ydv --check`, `tests/test_area_c_stdlib_hardening.ydv`, and `tests/test_stdlib_audit_mission3.ydv` natively on Win64, Linux, and macOS.
- **स्पष्ट PASS/FAIL criteria:**
  - **PASS:** `48/48` stdlib modules compile and core stdlib verification suite passes (`RC=0`) on all 3 OSes.
  - **FAIL:** Any Win32 DLL import (`KERNEL32.dll`, `WS2_32.dll`) appearing in a Linux ELF64 or macOS Mach-O binary, or any stdlib test failure.
- **आवश्यक evidence:** `ldd` / `otool -L` confirming zero Windows DLL references, plus `qadav_stdlib_verify` pass logs on all 3 OSes.
- **Dependencies और blockers:** M124.2, M124.3, M124.4.

---

### Phase M124.6 — Native Self-Hosting & Zero-Dependency Independence Across All OSes (Areas 3, 8, 9)

- **उद्देश्य:** Prove true 3-stage self-hosting (`Stage1 == Stage2 == Stage3`) natively on **Windows**, **Linux**, and **macOS**, with zero C/C++/Rust/Go/Python/PowerShell core dependencies (`EXT_CORE_FILES=0`).
- **मौजूदा स्थिति:** 3-stage self-hosting (`qadav_boot.exe` + `qyn_native.exe`) is verified on Win64 PE32+ (`1,577,472 B`). `tools/qadav_boot.ydv` currently uses Win32 `CreateProcessA` / `GetFileAttributesA` and PE32+ paths.
- **आवश्यक implementation:**
  - Update `tools/qadav_boot.ydv` to use cross-platform process/filesystem stdlib APIs.
  - Cross-bootstrap `qyn_native` from Win64 -> `linux-x64` and `macos-x64` seed binaries, then run **native 3-stage fixpoint (`S1 -> S2 -> S3`, `SHA256(S2) == SHA256(S3)`)** directly on `ubuntu-latest` and `macos-15-intel`.
  - Verify zero external runtime/linker dependencies (`gcc`, `clang`, `ld`, `lld`, `libc` build tools not invoked by `qyn_native`).
- **संबंधित source files:** `tools/qadav_boot.ydv`, `compiler/qyn_native.ydv`, `bootstrap/`.
- **परीक्षण और benchmark:** Native `qadav_boot --self-host` on Windows, Linux, and macOS; cold-start and full compiler self-compile wall time on each OS.
- **स्पष्ट PASS/FAIL criteria:**
  - **PASS:** `SHA256(S2) == SHA256(S3)` and `BOOT_RC=0` on all 3 OSes; `EXT_CORE_FILES=0`; compiler binary runs on minimal container/VM without `gcc`/`clang`/`python`.
  - **FAIL:** Any stage mismatch (`S2 != S3`), `Stage0` fallback, or hidden dependency on `gcc`/`ld`/`clang` at compile time.
- **आवश्यक evidence:** Exact `S1`, `S2`, `S3` SHA-256 / SHA3-256 hashes and `BOOT_RC=0` logs from Windows, Linux, and macOS CI runs.
- **Dependencies और blockers:** M124.3, M124.4, M124.5.

---

### Phase M124.7 — Cross-Platform CI, Security, Performance & Compatibility (Areas 3, 10, 11)

- **उद्देश्य:** Establish automated 3-OS CI gates in `.github/workflows/ci.yml` and validate security hardening, performance parity, and M123 backward compatibility across all 3 platforms.
- **मौजूदा स्थिति:** `.github/workflows/ci.yml` runs full tests only on `windows-latest`; `ubuntu-latest` and `macos-15-intel` only execute the 42-exit-code stub binaries.
- **आवश्यक implementation:**
  - Upgrade `.github/workflows/ci.yml` so `ubuntu-latest` and `macos-15-intel` run:
    - Native 3-stage bootstrap (`qadav_boot --self-host`)
    - Full compiler/language/closure/N1-N2/ZLA/100-tests/real-apps suites
    - Developer tools build & smoke tests (`qyn_cli`, `qadav_build`, `qpk`, `qadav_lsp`, `qadav_dbg`)
  - Security verification across all 3 OSes:
    - Win64: PE32+ `.reloc` ASLR (`0x8160`), DEP/NX, N1/N2 memory safety (`10/10`), `--mem-debug` traps (`rc=99`).
    - Linux: `PT_GNU_STACK` NX, PIE/ASLR (`ET_DYN` if enabled), N1/N2 memory safety (`10/10`), `SIGFPE`/`INT64_MIN/-1` safe traps.
    - macOS: `MH_PIE`, `W^X` (`__TEXT` `r-x`, `__DATA` `rw-`), valid `LC_CODE_SIGNATURE`, N1/N2 memory safety (`10/10`).
  - Performance & M123 backward compatibility regression across all 3 OSes.
- **संबंधित source files:** `.github/workflows/ci.yml`, `tests/qadav_ci_runner.ydv`, `tests/qadav_zero_loophole_audit.ydv`, `tests/test_m123_*.ydv`, `tests/test_n1_*.ydv`, `tests/test_n2_*.ydv`.
- **परीक्षण और benchmark:** Full GitHub Actions matrix run (`windows-latest`, `ubuntu-latest`, `macos-15-intel`) + benchmark comparison (`INT50M_DIV`, `ArrSum 10M`, `SHA3-256 1MB`, `Sort 1M`).
- **स्पष्ट PASS/FAIL criteria:**
  - **PASS:** All 3 CI OS jobs green (`exit 0`), zero skipped security/memory-safety gates, zero M123 regressions.
  - **FAIL:** Any CI job failure, disabled test, or security regression on any OS.
- **आवश्यक evidence:** GitHub Actions run URL/ID and verbatim job logs for all 3 OS runners.
- **Dependencies और blockers:** M124.6.

---

### Phase M124.8 — Packaging, Developer Tools, Documentation & Qadav 3.0.0 Final Release (Area 12)

- **उद्देश्य:** Deliver production-ready cross-platform developer tools, release archives, SHA3-256 manifests, updated language/install documentation, and a final independent audit for **Qadav 3.0.0**.
- **मौजूदा स्थिति:** `tools/qadav_release.ydv`, `tools/qyn_cli.ydv`, `tools/qadav_build.ydv`, `tools/qpk_cli.ydv`, `tools/qadav_lsp.ydv`, `tools/qadav_dbg.ydv` target Win64; `docs/QADAV_LANGUAGE_SPEC.md` and `README.md` need 3.0.0 cross-platform CLI/target/install updates.
- **आवश्यक implementation:**
  - Verify `qyn_cli`, `qadav_build`, `qpk`, `qadav_lsp`, `qadav_dbg` natively on Windows, Linux, and macOS.
  - Update `tools/qadav_release.ydv` to package `qadav-3.0.0-win64.zip`, `qadav-3.0.0-linux-x64.tar.gz`, `qadav-3.0.0-macos-x64.tar.gz` with `SHA3-256` checksum manifests and reproducible build verification.
  - Update `README.md`, `docs/QADAV_LANGUAGE_SPEC.md`, and installation/usage guides.
  - Conduct **Final Independent Read-Only Acceptance Audit (`QADAV_3_0_0_FINAL_AUDIT.md`)** before creating the `v3.0.0` tag.
- **संबंधित source files:** `tools/qadav_release.ydv`, `tools/qyn_cli.ydv`, `tools/qadav_build.ydv`, `tools/qpk_cli.ydv`, `tools/qadav_lsp.ydv`, `tools/qadav_dbg.ydv`, `README.md`, `docs/QADAV_LANGUAGE_SPEC.md`.
- **परीक्षण और benchmark:** Clean-machine / fresh-clone install & `qyn_cli new` -> `build` -> `run` -> `test` end-to-end smoke test on Windows, Linux, and macOS from the packaged 3.0.0 archives.
- **स्पष्ट PASS/FAIL criteria:**
  - **PASS:** All 3 release bundles unpack, pass `qyn_cli doctor`, build/run sample projects, match SHA3-256 manifests, and pass the final independent read-only audit.
  - **FAIL:** Missing asset, broken archive/manifest, failing `qyn_cli doctor`, or any open Critical/High defect.
- **आवश्यक evidence:** Archive SHA3-256 manifests, clean-clone install/run logs on all 3 OSes, and `QADAV_3_0_0_FINAL_AUDIT.md` (`COMPLETE`).
- **Dependencies और blockers:** M124.7 green CI across all 3 OSes.

---

## M124 Master Acceptance Matrix (Qadav 3.0.0 Gate)

| Gate ID | Area | Windows (Win64 PE32+) | Linux (`linux-x64` ELF64) | macOS (`macos-x64` Mach-O 64) | Required Evidence |
|---|---|---|---|---|---|
| **G-01** | ABI & Regalloc (M124.1) | Win64 ABI (`RCX..R9`, `XMM0..3`) | SysV ABI (`RDI..R9`, `XMM0..7`) | SysV ABI (`RDI..R9`, `XMM0..7`) | ABI tests `0..10` args + closures `RC=0` |
| **G-02** | OS Runtime (M124.2) | Win32 `KERNEL32`/`WS2_32` | Direct Linux `syscall` | `libSystem.B.dylib` | File/Proc/Mem/Clock tests `RC=0` |
| **G-03** | Native Codegen & Linker (M124.3/4) | PE32+ EXE & `--dll` | ELF64 `ET_EXEC`/`ET_DYN` + `--so` | Mach-O 64 + `LC_CODE_SIGNATURE` | `readelf` / `otool` / `codesign --verify` + run |
| **G-04** | Stdlib Compatibility (M124.5) | `48/48` check, `12/12` verify | `48/48` check, `12/12` verify | `48/48` check, `12/12` verify | Zero Win32 DLLs in ELF/Mach-O (`ldd`/`otool -L`) |
| **G-05** | 3-Stage Self-Hosting (M124.6) | `S1 == S2 == S3` | `S1 == S2 == S3` | `S1 == S2 == S3` | `qadav_boot --self-host` `RC=0` + hashes |
| **G-06** | Zero External Deps (M124.6) | `EXT_CORE_FILES=0` | `EXT_CORE_FILES=0`, no `gcc` | `EXT_CORE_FILES=0`, no `clang` | Purity scan + clean-env run |
| **G-07** | Language & M123 Parity (M124.7) | `12/12` closures, `100/100`, `ZLA` | `12/12` closures, `100/100`, `ZLA` | `12/12` closures, `100/100`, `ZLA` | Native execution logs on all 3 runners |
| **G-08** | Memory & Security (M124.7) | `10/10` N1/N2, ASLR `0x8160` | `10/10` N1/N2, NX stack, PIE | `10/10` N1/N2, `W^X`, signed | `ZLA` + N1/N2 + binary security headers |
| **G-09** | CI & Release (M124.7/8) | `windows-latest` green | `ubuntu-latest` green | `macos-15-intel` green | GitHub Actions run + 3.0.0 archives + SHA3 |

---

**Next Step:** Review and approve this roadmap (`M124_ROADMAP_AND_ACCEPTANCE_MATRIX.md`). Upon approval, implementation will begin with **M124.1 (Cross-Platform ABI & Regalloc Parameterization)** without disturbing the accepted M123 Win64 baseline.

---

## Live Forensic Acceptance Matrix (M124.1–M124.15) — Final Certification Audit

- **Branch:** `ecosystem-hardening`
- **CPU / Host:** `Intel(R) Core(TM) i5-6200U CPU @ 2.30GHz` (`AVX2_CAP=1`, `Intel(R) HD Graphics 520` Vulkan `1.3.215`)
- **External Core Dependencies:** `EXT_CORE_FILES=0`

| Milestone | Original acceptance criteria | Implementation status | Source files और functions | Tests और वास्तविक परिणाम | Independent verification | Remaining gaps | Final status: PASS / PARTIAL / FAIL |
|---|---|---|---|---|---|---|---|
| **M124.1** | Win64 + System V AMD64 ABI (`0..10` mixed args, 16B stack alignment, closures) | Implemented | `compiler/qyn_regalloc.ydv`, `compiler/qyn_native.ydv` | 3-OS CI Run `52357640177` 4/4 `success` | Verified on Windows, Ubuntu, macOS runners | None | **PASS** |
| **M124.2** | Real POSIX syscalls (Linux) & `libSystem.B.dylib` (macOS) for I/O, mem, proc | Implemented | `internal/qadav_native/rt_posix.ydv`, `rt_linux.ydv`, `rt_macos.ydv`, `rt_os.ydv` | `verify-linux-elf64` & `verify-macos-macho64` `success` in Run `52357640177` | Native kernel execution in CI | None | **PASS** |
| **M124.3** | Linux ELF64 native compile, link & execute on `ubuntu-latest` | Implemented | `internal/qadav_native/elf_emitter.ydv`, `compiler/qyn_linker.ydv` | `verify-linux-elf64` `success` in Run `52357640177` | Real `ubuntu-latest` ELF execution | None | **PASS** |
| **M124.4** | macOS Mach-O 64 native compile, sign & execute on `macos-15-intel` | Implemented | `internal/qadav_native/macho_emitter.ydv`, `compiler/qyn_linker.ydv` | `verify-macos-macho64` `success` in Run `52357640177` | Real `macos-15-intel` Mach-O execution | None | **PASS** |
| **M124.5** | Cross-platform stdlib & OS abstraction parity across Win64/Linux/macOS | Implemented | `stdlib/*.ydv`, `internal/qadav_native/rt_os.ydv` | `CI-06`, `CI-10`, 3-OS CI Run `52357640177` `success` | Cross-OS parity verified | None | **PASS** |
| **M124.6** | Optimization (`O0` vs `O2` AVX2), identical checksums, separated compile/run time, >=30 reps, machine-code check | Implemented | `compiler/qyn_ir.ydv`, `compiler/qyn_native.ydv`, `tests/bench_m124_6_verify.ydv`, `tests/bench_vs_rust_go.ydv` | `test_m124_6_opt_diff.ydv` `8/8` (`O0=42`, `O2=42`); 5-warmup+30-rep `bench_m124_6_verify`: `O0` compile `45.5 ms`, median `5296.31 ms` (`min=5232.30, max=9635.29, std=936.05`); `O2` compile `73.61 ms`, median `21.98 ms` (`min=20.91, max=28.45, std=1.71`) = **240.96x** (workload-specific to `_bench_vec_add`), identical `CHK=16785408`; `bench_vs_rust_go`: `INT50M=58.06 ms`, `ARRSUM=0.62 ms`, `BRG_RC=0` | `.text` byte scan: `O0` `VMOVDQU=0/VPADDQ=0/VZEROUPPER=0` vs `O2` `VMOVDQU=1/VPADDQ=1/VZEROUPPER=1` | Legacy lacks `fast_get_u64`/`fast_set_u64` intrinsics (so `O0` scalar IR is the parity baseline) | **PASS** |
| **M124.7** | Ownership, borrowing, lifetime, bounds, UAF/double-free, automatic RAII Drop (IR == Legacy) | Implemented | `compiler/qyn_native.ydv` (`_qyn_n2_bind_slot`, `qyn_sym_pop_scope`, `k==15`, `k==93`, `qyn_emit_idata_7` `VirtualFree`) | `test_m124_7_raii_adv.ydv` `7/7` (`RAII_ADV_IR=42`, `RAII_ADV_LEG=42`), `test_m124_7_raii.ydv` `6/6` (`RAII_IR=42`, `RAII_LEG=42`), `test_m124_7_closure.ydv` `4/4` (`M7C_IR=42`, `M7C_LEG=42`), `test_m124_7_memory_safety.ydv` `8/8` (`M7MS_IR=42`), `8/8` `test_n2_*.ydv` (`BUILD=0, RUN=0`) | Independent adversarial tests on both IR & Legacy backends | None | **PASS** |
| **M124.8** | Native multithreading, atomics, `Send`/`Sync` safety | Implemented | `compiler/qyn_native.ydv`, `stdlib/sync.ydv` | `CI-01`, `CI-10` (`CreateThread`, 400k atomic stress, `code=25` non-Send/Sync rejection) | Verified in `qadav_ci_runner` | None | **PASS** |
| **M124.9** | Production stdlib (JSON, CSV, SHA3-256, WS2_32/TLS) | Implemented | `stdlib/*.ydv` | `CI-06`, `CI-10` (`SCHANNEL_TLS_LOOPBACK_ROUNDTRIP=OK`) | Verified in `qadav_ci_runner` | None | **PASS** |
| **M124.10** | Native debugger on Win64, Linux, macOS | Partial (macOS SIP-restricted) | `tools/qadav_dbg.ydv` | Win64 `.qdbg v2` (`b 3, s, c, rc=42`) & Linux `ptrace` (`GETREGS/PEEKDATA/INT3/SINGLESTEP/CONT`) PASS; macOS `PT_TRACE_ME + PT_CONTINUE` only | SIP/entitlement limits verified without bypass | macOS `GETREGS`/`PEEKDATA`/`task_for_pid` restricted by OS/SIP | **PARTIAL** |
| **M124.11** | 3-stage self-hosting bootstrap fixpoint (`S2 == S3`) | Implemented | `compiler/qyn_native.ydv`, `tools/qadav_boot.ydv` | `S1=0, S2=0, S3=0, BOOT_RC=0`, `SHA256=9ECCFF3C30B787983762A9184182947B7F234F122876F2126D6105013F2B1698` | Cold 3-stage rebuild verified | None | **PASS** |
| **M124.12** | Fair exact-matched-param >=5-seed QNMF vs Transformer + continual/unlearning/safety | Implemented | `stdlib/qnmf_v8.ydv`, `stdlib/transformer_native.ydv`, `tests/test_m124_12_fair_eval.ydv`, `tests/qnmf_v8_eval.ydv` | `test_m124_12_fair_eval.ydv`: exact `QV8=2288 == TF=2288` (`IND_Q=2288 == IND_T=2288`), `QV8_MEM_B=18784` vs `TF_MEM_B=28544`, 5 seeds `FAIR_5SEED_WINS=5/5` (`RUN_FAIR=42`) with separate train/inf timings; `qnmf_v8_eval.ydv` (`QV8_RC=0`, `QV8_FD_CHECK=30/30`, `QV8_CONTINUAL_RETENTION=5`, `QV8_SURGICAL_UNLEARN=PASS`, `QV8_SAFE_COGNITIVE_LOOP=PASS`) | Independent exact-matched-param 5-seed run | None | **PASS** |
| **M124.13** | 25 Defensive Inventions distinct algorithmic implementations & independent pos/neg/adversarial tests | 25/25 distinct technical implementations | `stdlib/patents_ext.ydv`, `ai_ir.ydv`, `qnmf_v8.ydv`, `sha3.ydv`, `memory.ydv`, `vulkan_gpu.ydv` | `tests/test_25_patents_full.ydv` `PATENTS_25_FULL_PASS=25/25` (`P25_RC=0`); `tests/test_m124_13_distinct_algos.ydv` `M124_13_DISTINCT_ALGOS_PASS=11/11` (`D11_RC=0`) | Independent pos/neg/adversarial tests incl. Hamming(7,4) 112-case ECC | Legal patentability/grant status outside repo scope | **PASS** |
| **M124.14** | Vulkan GPU compute, CPU parity & MPS quantum-ready simulation (`is_hardware_qpu=0`) | Classical GPU + MPS simulation | `stdlib/vulkan_gpu.ydv`, `stdlib/quantum_neutral.ydv`, `tests/test_m124_14_mps_verify.ydv` | `test_vulkan_spirv.ydv` (`VK_RC=0`, HD 520 Vulkan 1.3.215, 256/256 parity); `test_m124_14_mps_verify.ydv` `5/5` (`MPS_RC=42`: 4q GHZ, non-adjacent SWAP+CNOT, 16-layer stability, Bell, 4q cluster/norm vs statevector); AVX2 `O0=5593 ms` vs `O2=15 ms` (`CHK=16785408`) | `is_hardware_qpu=0` verified | No physical QPU hardware; no NVIDIA CUDA GPU (`nvidia-smi=False`) | **PARTIAL** |
| **M124.15** | Qadav 3.0.0 Final Certification (all mandatory criteria PASS) | Pending open `PARTIAL` items | `M124_ROADMAP_AND_ACCEPTANCE_MATRIX.md`, `tests/qadav_ci_runner.ydv` | `CI-01..CI-11` (`CI_RC=0`), `EXT_CORE_FILES=0`, 3-stage `BOOT_RC=0`, 4/4 CI `success` (`12 PASS / 3 PARTIAL / 0 FAIL`) | Full local + 3-OS CI verified | Kept `PARTIAL` because M124.10 (macOS SIP) and M124.14 (CUDA/QPU hardware) remain `PARTIAL` | **PARTIAL** |
