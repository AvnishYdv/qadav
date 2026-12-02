# QADAV (.ydv) — M91 BOOTSTRAP VERIFICATION REPORT

| Stage | Compiler Used | Source | Output Artifact | SHA256 | Reproducible |
|---|---|---|---|---|---|
| **Stage 0** | Historical M89/M90 `bin/qyn_native.exe` | Prebuilt ancestor | `bin/qyn_native.exe` (pre-M91) | `97F76B0FE6AD6B4B878F4AED56260E9C909AF024ED97F9090A75208AD1CAE335` | Historical |
| **Stage 1** | M90/M91 ancestor compiler | `compiler/qyn_native.ydv` | `s1.exe` | `24987617AB79C68AF573EFB60DFFD442E71C1D4019EA55ED415751293B31F6C4` | Yes |
| **Stage 2** | `s1.exe` | `compiler/qyn_native.ydv` | `s2.exe` | `5C8D8BD365B1BC8275799D8D9CE43910BD7B3144C13277803E573119F6C2F0E0` | Yes |
| **Stage 3** | `s2.exe` | `compiler/qyn_native.ydv` | `s3.exe` | `5C8D8BD365B1BC8275799D8D9CE43910BD7B3144C13277803E573119F6C2F0E0` | Yes |
| **Stage 4** | `s3.exe` | `compiler/qyn_native.ydv` | `s4.exe` (`bin/qyn_native.exe`) | `5C8D8BD365B1BC8275799D8D9CE43910BD7B3144C13277803E573119F6C2F0E0` | **MATCH=True** |

**What this proves:** `compiler/qyn_native.ydv` compiles itself deterministically to a fixed-point PE32+ binary (`Stage2 == Stage3 == Stage4`, `530,944` bytes).  
**Limitation:** Stage 0 is a pre-existing compiled binary ancestor; from-scratch clean-room C/Rust Stage 0 reconstruction was not re-run in M91.
