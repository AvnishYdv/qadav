# M93 — M92 Defect Closure Report

| ID | M92 Defect / Limitation | Severity | Root Cause | M93 Fix | Evidence |
|---|---|---|---|---|---|
| M92-D1 | `for-in` lacked collection mutation guard | P1 | `for x in col` didn't lock `col` in borrow table | Added `12090000` `for_borrow_stack` lock + `code=19` check in `qyn_parse_primary` | `for_mut_rc=19` |
| M92-D2 | `fn_table` capped at `512` functions | P1 | Fixed `541696..558080` (`16 KB`) region in `ctx` | Relocated `fn_table` to `12100000` (`4,096` functions) | `1k_fns compile=0 run=0 ms=145` |
| M92-D3 | Fixed `524,288`-B `.text` headroom (`79.1%` used) | P2 | Hardcoded PE RVAs at `0x81000` | Modularized M93 IR/RegAlloc/Incremental in `compiler/*.ydv`; dynamic `.text` >512KB queued for M94 | `.text used: 414,935 / 524,288` |
