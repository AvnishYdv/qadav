# QADAV WEB, HTTPS & DATABASE VALIDATION

## 1. Web & TLS Stack
- **HTTP/1.1 Server (`stdlib/http.ydv`):** Verified via `examples/qadav_ecosystem_showcase` (`SHOWCASE_APP_TESTS_PASS=7/7` covering `GET /`, `GET /about`, `POST /submit` valid & `400` invalid, `GET /api/status`, `POST /api/submit`, `GET /nonexistent` `404`).
- **Authenticated AI Serving (`examples/ecosystem_projects/proj_f_ai_web_deploy.ydv`):**
  - `GET /health` -> `{"status":"ok","model":"QnmfV8","params":2288,"hw_backend":2}`
  - Unauthenticated `GET /predict?token=3` -> `HTTP=401` `{"error":"unauthorized","hint":"Authorization: Bearer qadav_sec_300 required"}`
  - Authorized `GET /predict?token=3` -> `HTTP=200` `{"input_token":3,"predicted_next":4,"top_logit_m":8599}`
  - Authorized `GET /predict?token=99` -> `HTTP=400` `{"error":"token out of range 0..9"}` (multi-digit parser fixed)
  - Authorized `GET /predict?token=abc` -> `HTTP=400` `{"error":"token out of range 0..9"}`
- **TLS (`tests/qadav_tcp_tls_test.ydv`):** Win64 Schannel loopback verified (`SCHANNEL_CLIENTHELLO_BYTES=153`, `SCHANNEL_TLS_LOOPBACK_ROUNDTRIP=OK ENC_C2S=48 DEC_C2S=19 ENC_S2C=46 DEC_S2C=17`, `TLS_RC=0`).

## 2. Database Stack (`stdlib/db_native.ydv`)
- **Actual Implementation:** Bounded fixed-schema transactional key-row store (max 256 rows, pure `.ydv`, zero C/SQLite), supporting `db_open`, `db_save`, `db_close`, `db_begin`, `db_commit`, `db_rollback`, unique-key check (`-3`), `atomic_cas64` concurrency locking, and magic-header validation.
- **Verified (`examples/ecosystem_projects/proj_de_secure_db.ydv`):** `PROJ_DE_DB_PASS active=3 concurrency=4threads corrupt_recovery=OK`, `DE_RC=0`.
- **Not Implemented:** Full SQL query parser/planner, SQLite/PostgreSQL/MySQL wire protocols, HTTP/2, and WebSocket server loops.
