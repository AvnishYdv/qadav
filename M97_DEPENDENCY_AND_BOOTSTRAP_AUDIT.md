# M97 Dependency and Bootstrap Audit

**Tested Commit:** `28d24c73374c9b93502d6b422f93159f4bf5e231`  

## 1. Build-Time vs Runtime Dependencies
- **Runtime:** Generated `.exe` binaries depend only on Windows x64 `kernel32.dll` (`ExitProcess`, `GetStdHandle`, `WriteFile`, `VirtualAlloc`). Zero C/C++, Go, Rust, Python, or LLVM/Clang/LLD.
- **Build-Time:** `scripts/bootstrap.ps1` uses PowerShell orchestration and the tracked Stage 0 seed `bootstrap/stage0/qyn_stage0_seed.exe` (`1,055,232 B`, `SHA256=C7F9B7FDB91E7717F16B632538891990553A0876F766D5FB86857BC4E3C1A188`, itself compiled from M96-C1 seed `3E66AB39...` after lifting `.text` to 1 MB).

## 2. Clean-Clone 3-Stage Bootstrap Results (`28d24c7`)
- `PRE_EXISTING_BIN_QYN_NATIVE=False`
- **Stage 0 Verified:** `C7F9B7FDB91E7717F16B632538891990553A0876F766D5FB86857BC4E3C1A188` (`1,055,232 B`)
- **Stage 1:** `9B7ADC6C4BBF54BAB2198276988813D4E5101352851DD7DABC201E4EE86BE219` (`1,055,232 B`, `797.13 ms`)
- **Stage 2:** `9B7ADC6C4BBF54BAB2198276988813D4E5101352851DD7DABC201E4EE86BE219` (`1,055,232 B`, `696.65 ms`)
- **Stage 3:** `9B7ADC6C4BBF54BAB2198276988813D4E5101352851DD7DABC201E4EE86BE219` (`1,055,232 B`, `684.92 ms`)
- `Stage2 == Stage3 = True | Stage1 == Stage2 == Stage3 = True`
- **GitHub Actions Run `46873700297`:** All 10/10 steps `success` (`windows-latest`).
