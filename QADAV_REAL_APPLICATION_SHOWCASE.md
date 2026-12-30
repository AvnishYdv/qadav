# QADAV REAL APPLICATION SHOWCASE

1. **QADAV ECOSYSTEM SHOWCASE (`examples/qadav_ecosystem_showcase/`):**
   - 3-package transitive DAG (`showcase_core@1.0.0` ← `showcase_store@1.1.0` ← `showcase_web@1.2.0`), Ed25519 signed & SHA3-256 lockfile-verified (`qadav.lock`).
   - Automated tests: `SHOWCASE_APP_TESTS_PASS=7/7`.
   - Reproducible clean-checkout build: `SHA_A == SHA_B == EED9086E82353B0DCD3733265DF09A5EF70F816A117F45626340DFE5A6B800AB`.
   - Verified in live Chrome browser + `curl.exe`: Home (`/`), About (`/about`), Dashboard (`/dashboard`), Form (`POST /submit`), JSON API (`/api/status`, `/api/submit`), `404`.
2. **Project A (`examples/ecosystem_projects/proj_a_native_ai.ydv`):** `NativeMLP` training + checkpoint save/reload (`RELOAD_VAL_ACC=4/4`, `A_RUN=0`).
3. **Project B (`examples/ecosystem_projects/proj_b_transformer.ydv`):** `NativeTransformer` training & inference (`ACC=12/16`, `B_RC=0`).
4. **Project C (`examples/ecosystem_projects/proj_c_qnmf.ydv`):** `QnmfV8Model` training & inference (`ACC=14/16`, `C_RC=0`).
5. **Projects D & E (`examples/ecosystem_projects/proj_de_secure_db.ydv`):** `db_native` ACID transactions, rollback, duplicate rejection, persistence (`DE_RC=0`).
6. **Project F (`examples/ecosystem_projects/proj_f_ai_web_deploy.ydv`):** Live `QnmfV8` HTTP inference server on `127.0.0.1:18082` (`/health`, `/predict?token=3`).
