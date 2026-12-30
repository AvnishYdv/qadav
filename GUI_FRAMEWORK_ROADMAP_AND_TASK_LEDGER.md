# QADAV GUI FRAMEWORK ROADMAP & TASK LEDGER (Within `M124.1–M124.15`)

- **Branch:** `ecosystem-hardening`
- **No New Top-Level Milestones:** All tasks stay strictly within `M124.1–M124.15` (NO `M124.16`, NO `M125`).
- **Primary Language:** Pure `.ydv` (`USER32.dll`, `GDI32.dll`, `COMDLG32.dll` dynamically loaded; static PE import `KERNEL32.dll` only).

| Task | Description | Source File(s) | Status | Next Action |
|---|---|---|---|---|
| **TASK 1** | Qadav IDE: `64 KB` stdout/stderr capture, separate Build/Run files, multiline scrolling editor/output, `Stop` button & `TerminateProcess` timeout (`15000 ms`), exit code, handle cleanup | `examples/qadav_ide/qadav_ide.ydv` | **DONE** (base) / **PARTIAL** (live pipe streaming while running) | Switch child launch to background thread + live pipe drain for truly continuous streaming |
| **TASK 2** | Project Management: New/Open/Save Project, multi-file tree, Save All, clickable compiler file:line errors | `examples/qadav_ide/qadav_ide.ydv` | **PENDING** | Add `ListBox` file tree bound to `qadav.pkg` + `Save All` + clickable error parser |
| **TASK 3** | File Viewer: Remove `255`-byte display limit, multiline scrollable viewer (`32 KB` read / `>2 KB` verified), clipboard roundtrip, anchor resize | `examples/gui_file_viewer/file_viewer.ydv` | **DONE** | Add UTF-8 -> UTF-16 (`SetWindowTextW`) wide-char rendering for full Unicode files |
| **TASK 4** | Neural Studio: Real 3-model execution (`QNMF-v8`, `NativeTransformer`, `NativeMLP`), dataset file load, magic-header checkpoint (`tok_emb` + `wo`) | `examples/qadav_neural_studio/gui_app.ydv` | **PARTIAL** | Expand checkpoint format to serialize `NativeTransformer` & `NativeMLP` full layers and verify post-reload inference parity on all 3 |
| **TASK 5** | GUI Framework: Event-driven `WM_COMMAND`/`WM_KEYDOWN`/`WM_CHAR`/`WM_MOUSEMOVE`/`WM_LBUTTONDOWN`/`WM_LBUTTONUP`/`WM_SIZE`, 7 controls + multiline scrolling edit, Menu, Popup Menu, `GDI32` chart, `COMDLG32` dialogs, `MoveWindow` anchor resize, Clipboard | `stdlib/gui_win32.ydv` | **DONE** (core) / **PARTIAL** (drag-and-drop `WM_DROPFILES` & full declarative layout tree) | Add `DragAcceptFiles`/`WM_DROPFILES` and nested flex/grid layout container |
| **TASK 6** | Task continuity ledger preserving all completed and pending tasks | `GUI_FRAMEWORK_ROADMAP_AND_TASK_LEDGER.md` | **DONE** | Keep updated on every GUI/IDE commit |
