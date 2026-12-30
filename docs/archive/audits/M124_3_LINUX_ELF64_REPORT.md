# QADAV (.ydv) — M124.3 LINUX ELF64 NATIVE COMPILATION & LINKING REPORT

**Branch:** `ecosystem-hardening`  
**Base HEAD:** `43164f1ad1b8851db4b672fdeb26b1ab2b76c726`  
**Host OS:** Windows 10 AMD64 (No WSL distro installed; Docker not installed)  
**Scope:** M124.3 — Linux ELF64 Native Compilation & Linking (M124.2 source modules preserved untouched)

---

## 1. ELF64 Native Compilation & Linking Architecture

### A. Compiler Pipeline (`compiler/qyn_native.ydv`)
- `--target linux-x64` sets `ctx+624 = 1`, propagating `target_abi = 1` (System V AMD64 ABI) to:
  - User functions (`m.target_abi`) and generic instantiations (`mg.target_abi`).
  - Runtime helper IR modules (`m_tbl`, `ma`, `mf`, `mc`, `mt`, `mc`, `mi`, `mp`).
  - `__rt_slab_alloc` (`fn_pcs[2039]`): when `ctx+624 > 0`, emits a direct `jmp qword ptr [rip + VirtualAlloc]` (`FF 25 ...`, `sym=5`) so System V arguments `(RDI, RSI, RDX, RCX)` pass directly to the Linux `sys_mmap` trampoline.
- **Linux `_start` Entry Stub** (21 bytes, zero external relocations):
  - `and rsp, -16` (`48 83 E4 F0`)
  - `call main` (`E8 <disp32>`)
  - `mov rdi, rax` (`48 89 C7`)
  - `mov eax, 60` (`B8 3C 00 00 00`, Linux `sys_exit`)
  - `syscall` (`0F 05`)
  - `ud2` (`0F 0B`)
- **Link Dispatch**: When `ctx+624 == 1`, `qyn_native.ydv` calls `elf_link_raw(...)` instead of `coff_write_obj_ex_ptr` + `coff_link_objects_raw`.

### B. Static ELF64 Linker (`elf_link_raw` in `compiler/qyn_linker.ydv`)
- **Linking Model (Honest Status):**
  - **Implemented:** Static, self-contained `ET_EXEC` (`EM_X86_64=62`, `EV_CURRENT=1`) ELF64 linking with 3 page-aligned `PT_LOAD` segments:
    1. `PH[0]` (`PF_R | PF_X = 5`, `foff=0x1000`, `vaddr=0x401000`): `.text` + appended Linux x86-64 syscall trampolines.
    2. `PH[1]` (`PF_R = 4`, `.rodata`): constant/string data + 48-entry 64-bit GOT/trampoline pointer table (`got_vaddr`).
    3. `PH[2]` (`PF_R | PF_W = 6`, `.data`): writable 4096-byte-aligned `.data` segment.
  - **Relocation Resolution:** Resolves all `REL32` relocations (`sym_id=1` -> `.rodata`, `sym_id=45` -> `.data`, `sym_id=2..44` -> `got_vaddr + (sym_id - 2) * 8`) with `disp32 = (target_va + addend) - (text_vaddr + patch_off + 4)`.
  - **Not Implemented (Not Claimed):** Dynamic ELF64 linking (`PT_INTERP`, `PT_DYNAMIC`, `.dynsym`, `.rela.plt`, `ET_DYN`/PIE) and Linux `CreateProcessA` (`fork`/`execve`) process spawning are NOT implemented and NOT claimed.

### C. Linux Syscall Trampolines (`.text` -> `sys_*`)
- `ExitProcess` (slot 0) -> `sys_exit(60)`
- `GetStdHandle` (slot 1) -> maps `-11 -> 1`, `-10 -> 0`, `-12 -> 2`
- `WriteFile` (slot 2) -> `sys_write(1)`
- `VirtualAlloc` (slot 3) -> `sys_mmap(9)` (`MAP_PRIVATE | MAP_ANONYMOUS = 34`, `PROT_RW=3` or `PROT_RWX=7`)
- `CreateFileA` (slot 4) -> `sys_openat(257)` (`AT_FDCWD=-100`, `O_RDONLY=0` / `O_WRONLY|O_CREAT|O_TRUNC=577` / `O_RDWR=2`)
- `ReadFile` (slot 5) -> `sys_read(0)`
- `CloseHandle` (slot 6) -> `sys_close(3)`
- `DeleteFileA` (slot 8) -> `sys_unlinkat(263)`
- `VirtualFree` (slot 12) -> `sys_munmap(11)`
- `QueryPerformanceCounter` (slot 22) / `QueryPerformanceFrequency` (slot 23) -> `sys_clock_gettime(228, CLOCK_MONOTONIC)`
- Unsupported slots return `-38` (`-ENOSYS`).

---

## 2. Verification Results

### A. Cross-Compilation & ELF64 Structure Verification (Windows 10 Host)
- Compiled `tests/test_m124_3_linux_elf64.ydv` (`-I stdlib --target linux-x64 --ir-backend`):
  - `ELF_M124_3_COMP=0` (`[IR-BACKEND] fns=45`)
  - Binary size: `53,248` bytes
  - Header: `MAGIC=7F 45 4C 46`, `TYPE=2 (ET_EXEC)`, `MACH=62 (EM_X86_64)`, `ENTRY=0x40A4B4`, `PHNUM=3`
  - Segments: `PH[0]` (`type=1 flags=5 foff=0x1000 vaddr=0x401000 fsz=38435`), `PH[1]` (`type=1 flags=4 foff=0xB000 vaddr=0x40B000 fsz=520`), `PH[2]` (`type=1 flags=6 foff=0xC000 vaddr=0x40C000 fsz=4096`)
- Also compiled & executed `tests/test_m124_3_linux_elf64.ydv` on Win64:
  - `WIN_M124_3_COMP=0`, `M124_3_ELF64_PASS=5/5`, `WIN_M124_3_RUN=42`.

### B. Win64 Regression & 3-Stage Bootstrap
- `.\bin\qadav_boot.exe`: **PASS** (`BOOT_RC=0`, `BOOTSTRAP_STAGE1_EQ_STAGE2_EQ_STAGE3_BYTES:1602560`, `BOOTSTRAP_SEED_USED:NONE`, SHA3-256 fixed-point verified).
- `.\bin\qadav_ci_runner.exe`: **PASS** (`CI_RC=0`, `CI-01..CI-11` all `[PASS]`).
- `.\bin\qadav_stdlib_verify.exe`: **PASS** (`STDLIB_RC=0`, `12/12` modules verified).
- `tests/test_m123_closures_adv.ydv`: **PASS** (`ADV_COMP_RC=0`, `M123_CLOSURES_ADV_PASS=12/12`, `ADV_RUN_RC=0`).
- `EXT_CORE_FILES`: `0`.

### C. Linux & macOS Native Execution Status (Honest Reporting)
| Platform / Check | Status | Details |
| --- | --- | --- |
| Linux ELF64 Binary Generation & Structural Verification | **PASS** | `ET_EXEC`, `EM_X86_64`, 3 `PT_LOAD` segments, `REL32` + syscall trampolines emitted. |
| Linux Native Execution (`ubuntu-latest` CI wired) | **PENDING (CI) / BLOCKED (Local)** | Host has no WSL distro or Docker. `.github/workflows/ci.yml` (`verify-linux-elf64`) is updated to run `file`, `readelf -h`, `readelf -l`, and execute `./bin/qadav_linux_m124_3` (`test "$rc2" -eq 42`). |
| M124.2 Linux Native Runtime Verification | **PENDING** | Remains pending until `verify-linux-elf64` runs on `ubuntu-latest`. |
| macOS Mach-O 64 Native Execution | **BLOCKED** | Not counted as PASS; out of M124.3 scope. |
