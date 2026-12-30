# QADAV SECURITY AUDIT

1. **Compile-Time Safety (`CI-03`, `CI-10`, `test_n1_*`, `test_n2_*`):**
   - 11 negative compile-time gates (`rc=2, 4, 5, 10, 16, 17, 19, 21, 22, 34, 35`) + non-`Send`/`Sync` thread capture rejection (`code=25`).
   - `10/10` N1/N2 type-safety, ownership, borrowing, lifetime, bounds, UAF, and double-free tests pass (`BUILD=0`, `RUN=0`).
2. **Automatic RAII (`tests/test_m124_7_raii_adv.ydv`):**
   - `7/7` pass (`RUN=42`) identically on both `--ir-backend` and `--legacy-only-ir`.
3. **Runtime Fault Isolation (`CI-04`):**
   - Array OOB and `--mem-debug` NULL dereference trap cleanly with `rc=99`.
4. **Concurrency & Atomics (`tests/test_m124_8_concurrency.ydv`, `CI-10`):**
   - `10/10` concurrency tests pass (`16` threads join, `8` threads `1.2M` atomics, `QMutex`, `QRecMutex`, `QRWLock`, MPMC queue, `QCondVar`, `QTLS`, concurrent alloc/free) + 4-thread `400k` atomic stress.
5. **Cryptography & Package Integrity:**
   - Pure-`.ydv` FIPS-202 SHA3-256 (`CI-06`, `P25_RC=0`), Ed25519 package signing & lockfile verification (`examples/qadav_ecosystem_showcase`), Win64 Schannel TLS loopback (`TLS_RC=0`).
6. **Compiler Fuzzing:**
   - `15/15` malformed/randomized `.ydv` inputs handled without compiler crashes (`CRASHES=0`).
