# QADAV WEB, HTTPS & DATABASE REPORT

## 1. Native HTTP, Auth & TLS
- **HTTP Server (`stdlib/http.ydv`):** Fixed Win64 32-bit `recv` sign-extension (`0xFFFFFFFF` → `-1`) in `http_recv_message`.
- **Authenticated AI Endpoint (`examples/ecosystem_projects/proj_f_ai_web_deploy.ydv`):** `Authorization: Bearer qadav_sec_300` enforced (`401` on unauthorized, `400` on invalid token, `200` on authorized, `F_CONC_8=8` concurrent requests).
- **TLS (`tests/qadav_tcp_tls_test.ydv`, `CI-10`):** `SCHANNEL_CLIENTHELLO_BYTES=153`, `SCHANNEL_TLS_LOOPBACK_ROUNDTRIP=OK ENC_C2S=48 DEC_C2S=19 ENC_S2C=46 DEC_S2C=17`, `TLS_RC=0`.
- **Showcase Web App (`examples/qadav_ecosystem_showcase/`):** Live Chrome + `curl.exe` verified (`GET /`, `/about`, `/dashboard`, `/api/status`, `POST /submit`, `POST /api/submit`, `404`), `SHOWCASE_APP_TESTS_PASS=7/7`.

## 2. Native Transactional Key-Row Store (`stdlib/db_native.ydv`)
- **Scope:** Bounded fixed-schema transactional key-row store (pure `.ydv`, max 256 rows, zero C/SQLite) — **not** a full SQL RDBMS.
- **Features:** `db_open`, `db_save`, `db_close`, `db_begin`, `db_commit`, `db_rollback`, `db_insert` (unique key check `-3`), `db_select_by_key`, `db_update_by_key`, `db_delete_by_key`, `atomic_cas64` concurrency lock, magic-header validation on open.
- **Verification (`examples/ecosystem_projects/proj_de_secure_db.ydv`):**
  - Command: `.\bin\qyn_cli.exe build examples\ecosystem_projects\proj_de_secure_db.ydv -o bin\proj_de_secure_db.exe; .\bin\proj_de_secure_db.exe`
  - Output: `PROJ_DE_DB_PASS active=3 concurrency=4threads corrupt_recovery=OK`, `DE_RC=0`.
- **Limitation:** Full SQL query engine, SQLite/PostgreSQL/MySQL wire protocols, and HTTP/2 + WebSocket server loops are not yet implemented in `stdlib/`.
