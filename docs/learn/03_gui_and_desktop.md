# Learn Qadav (3/3): Native Win32 Desktop GUI

Build standalone native Windows desktop apps in pure `.ydv` with `import gui_win32;` (zero Electron, zero HTML/JS, zero web server; static PE import `KERNEL32.dll` only).

## Available APIs (`stdlib/gui_win32.ydv`)
- **Forms & Controls:** `gui_form_new`, `gui_add_label`, `gui_add_textbox`, `gui_add_multiline_edit`, `gui_add_button`, `gui_add_checkbox`, `gui_add_radio`, `gui_add_listbox`, `gui_add_combobox`
- **Events:** `gui_on_click`, `gui_on_key`, `gui_on_char`, `gui_on_mouse`, `gui_on_mouse_move`, `gui_on_mouse_up`, `gui_on_resize`, `gui_take_pending_command`
- **Menus & Dialogs:** `gui_menu_new`, `gui_menu_add_item`, `gui_menu_attach`, `gui_popup_menu_new`, `gui_open_file_dialog`, `gui_save_file_dialog`
- **Layout, Clipboard & Drawing:** `gui_move_item`, `gui_anchor_resize`, `gui_clipboard_set_text`, `gui_clipboard_get_text`, `gui_draw_loss_chart`
- **Lifecycle:** `gui_run_until_close`, `gui_destroy`, `gui_form_free`, `gui_close`

## Ready Examples
- `examples/gui_counter_app/counter_app.ydv`
- `examples/gui_file_viewer/file_viewer.ydv`
- `examples/gui_showcase_full/gui_showcase.ydv`
- `examples/qadav_ide/qadav_ide.ydv`
- `examples/qadav_neural_studio/gui_app.ydv`
