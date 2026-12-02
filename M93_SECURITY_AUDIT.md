# M93 Security Audit

- **IR Verifier Safety:** Rejects invalid opcodes (`1`), type mismatches (`2`), out-of-range branch targets (`3`), unreachable blocks (`4`), missing terminators (`5`), and invalid operands (`6`) before codegen.
- **For-In Borrow-Lock Guard:** Rejects `arr_push`/`vec_push` on actively iterated collections at compile time (`for_mut_rc=19`).
- **Incremental Cache Integrity:** Magic `"QINC:"` + 16-hex-digit FNV-1a key check safely rejects corrupted manifests (`miss_corrupt=0`).
- **All M88–M92 Security Suites:** `agke_tamper`, `pcc`, `cb_srcpp`, `stack_cap_neg_rc=18` all `PASS` (`rc=0`).
