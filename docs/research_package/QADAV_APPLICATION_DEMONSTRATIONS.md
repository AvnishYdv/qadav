# QADAV APPLICATION DEMONSTRATIONS

1. **Qadav Ecosystem Showcase (`examples/qadav_ecosystem_showcase/`):** 3-package DAG (`showcase_core@1.0.0` <- `showcase_store@1.1.0` <- `showcase_web@1.2.0`), `SHOWCASE_APP_TESTS_PASS=7/7`, `SHOWCASE_TEST_RC=0`.
2. **Project A (`examples/ecosystem_projects/proj_a_native_ai.ydv`):** `NativeMLP` `2->16->4`, 64 samples, 120 epochs, checkpoint parity (`CKPT_PARITY=1`, `ACC=64/64`, `A_RC=0`).
3. **Project B (`examples/ecosystem_projects/proj_b_transformer.ydv`):** `NativeTransformer` (`1688` params, `ACC=12/16`, `TRAIN_US=28693`, `B_RC=0`).
4. **Project C (`examples/ecosystem_projects/proj_c_qnmf.ydv`):** `QnmfV8Model` (`2288` params, `ACC=14/16`, `TRAIN_US=28137`, `C_RC=0`).
5. **Projects D & E (`examples/ecosystem_projects/proj_de_secure_db.ydv`):** `db_native` bounded transactional key-row store, ACID commit/rollback, 4-thread concurrency, corrupt-magic recovery (`PROJ_DE_DB_PASS active=3 concurrency=4threads corrupt_recovery=OK`, `DE_RC=0`).
6. **Project F (`examples/ecosystem_projects/proj_f_ai_web_deploy.ydv`):** Live Bearer-authenticated `QnmfV8` HTTP inference server on `127.0.0.1:18082` (`F_HEALTH`, `F_UNAUTH`, `F_AUTH_OK`, `F_CONC_8=8`).
