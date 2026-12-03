# M115 — Test Evidence Index (Corrected)

All tests below were executed on `Microsoft Windows NT 10.0.19045.0` (`X64`) using `bin/qyn_native.exe` (`SHA256=660EA2683D3100B9B2BFDFC4F1DBADAE378BCA2C16FFE7AB4C28BAB393E522D7`, `1,012,224` bytes, `[IR-BACKEND] fns=242`).

## 1. Reproducible 3-Stage Bootstrap (`scripts/bootstrap.ps1`)
- **Command:** `powershell -ExecutionPolicy Bypass -File scripts/bootstrap.ps1`
- **Observed Output:**
  - `Stage 0` (`bootstrap/stage0/qyn_stage0_seed.exe`): `SHA256=660EA2683D3100B9B2BFDFC4F1DBADAE378BCA2C16FFE7AB4C28BAB393E522D7` (`1012224` bytes)
  - `Stage 1`: `SHA256=660EA2683D3100B9B2BFDFC4F1DBADAE378BCA2C16FFE7AB4C28BAB393E522D7` (`1012224` bytes, `5858.07ms`)
  - `Stage 2`: `SHA256=660EA2683D3100B9B2BFDFC4F1DBADAE378BCA2C16FFE7AB4C28BAB393E522D7` (`1012224` bytes, `5856.52ms`)
  - `Stage 3`: `SHA256=660EA2683D3100B9B2BFDFC4F1DBADAE378BCA2C16FFE7AB4C28BAB393E522D7` (`1012224` bytes, `5848.49ms`)
  - `Fixed-Point Check: Stage2==Stage3=True | Stage1==Stage2==Stage3=True` (`exit 0`)

## 2. Independent M115 Release Audit (`scripts/test_m115_v1_release_audit.ps1`)
- **Command:** `powershell -ExecutionPolicy Bypass -File scripts/test_m115_v1_release_audit.ps1`
- **Observed Tool Binaries (`--ir-backend`):**
  - `bin/qyn_cli.exe`: `[IR-BACKEND] fns=5`, `sha256=C410B1820E791161ADC34B5E5EEE48C27C590F5700A719AC7258663FE206CD6C`
  - `bin/qadav_lsp.exe`: `[IR-BACKEND] fns=11`, `sha256=F9999B819AE3B098513088F4CAF31498FE6D806E37C8E9A3EE194497BADE0EC3`
  - `bin/qadav_dbg.exe`: `[IR-BACKEND] fns=5`, `sha256=645D4A052561B8FDF8306DF619BEE0C22CB39A662B751523660F9F7056FA5275`
  - `bin/qpk.exe`: `[IR-BACKEND] fns=6`, `sha256=207D7961C5CFD26627C11756BDBDCF51DC761670BE7341235BA8D4CB487C13BB`
- **Observed Test Cases (`passed=7 failed=0`, `exit 0`):**
  - `M115-A`: `[TOOLS FUNCTIONAL] qyn_cli=OK qadav_lsp(JSON-RPC)=OK qadav_dbg(OOB=99)=OK qpk(init/lock/verify/tamper)=OK`
  - `M115-B`: `[IR-BACKEND] fns=2`, `bin_sha256=1EE054414360C1F8A384F6B694B9B4B75563557D3CFE10E0E7FDF6F2C0CFC760 (8192 B)`, `rc=0`, `stdout='M115_THREAD_OK workers=4 exit_code=77 atomic_total=40000'`
  - `M115-C`: `[IR-BACKEND] fns=27`, `bin_sha256=D6CFC655BCD27D7ED71D87E9A4C8A29EC8A039B7EBFA7C74129CC3929869F69D (41472 B)`, `rc=0`, `stdout='M115_MEM_SAFETY_OK gc_reclaimed=2 kept=1 qregion=OK safebuf=OK'`
  - `M115-D1`: `[IR-BACKEND] fns=7`, `bin_sha256=8100C992FF7731EA70A43CC0C6F4C936259C2F613F9E9014CCD6DC7B6E494BD1 (18944 B)`, `rc=0`, `stdout='M115_SHA3_KAT_OK empty=PASS abc=PASS ct_cmp=PASS'`
  - `M115-D2`: `[IR-BACKEND] fns=39`, `bin_sha256=847DBA29EFF1FF2F82CDBCFE9161FDEE61F932115B6E40FC99D939242113F2DF (43520 B)`, `rc=0`, `stdout='M115_STDLIB_FULL_OK json=OK csv=OK stack_queue_option=OK'`
  - `M115-E1`: `[IR-BACKEND] fns=2`, `bin_sha256=976ADDC1B0889CB16C5297C82F418AEB27F39AA83A481297D4E93307722E3EF7 (8704 B)`, `rc=0`, `stdout='M115_LANG_EDGE_OK mod_neg_min=OK generics=OK match=OK short_circuit=OK'`
  - `M115-E2`: `[IR-BACKEND] fns=1`, `bin_sha256=DE9C0BBA8BB5A5415C45432EB7C0339A4D4E53623432C888031D4E4DCECD6D60 (3072 B)`, `rc=-1073741676` (`0xC0000094 STATUS_INTEGER_DIVIDE_BY_ZERO`)

## 3. Complete Existing Regression Suite
- All 29 M88–M110 & QNMF suites passed (`task-77358`), and after the final `op == 6/7` zero-divisor alignment fix, `test_m115_v1_release_audit.ps1` (`7/7`) and `test_m95_production_backend.ps1` (`4/4`) both passed (`exit 0`).
