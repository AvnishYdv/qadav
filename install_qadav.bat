@echo off
setlocal
echo ================================================================================
echo   QADAV (.ydv) - PURE NATIVE WINDOWS BUILDER (ZERO POWERSHELL)
echo ================================================================================
if not exist "%~dp0bin" mkdir "%~dp0bin"
"%~dp0bootstrap\stage0\qyn_stage0_seed.exe" "%~dp0tools\qadav_boot.ydv" -I "%~dp0internal\qadav_native" --ir-backend -o "%~dp0bin\qadav_boot.exe"
if %ERRORLEVEL% NEQ 0 exit /b %ERRORLEVEL%
"%~dp0bin\qadav_boot.exe"
if %ERRORLEVEL% NEQ 0 exit /b %ERRORLEVEL%
"%~dp0bin\qyn_native.exe" "%~dp0tools\qyn_cli.ydv" --ir-backend -o "%~dp0bin\qyn_cli.exe"
if %ERRORLEVEL% NEQ 0 exit /b %ERRORLEVEL%
"%~dp0bin\qyn_native.exe" "%~dp0tools\qadav_lsp.ydv" --ir-backend -o "%~dp0bin\qadav_lsp.exe"
if %ERRORLEVEL% NEQ 0 exit /b %ERRORLEVEL%
"%~dp0bin\qyn_native.exe" "%~dp0tools\qadav_dbg.ydv" --ir-backend -o "%~dp0bin\qadav_dbg.exe"
if %ERRORLEVEL% NEQ 0 exit /b %ERRORLEVEL%
"%~dp0bin\qyn_native.exe" "%~dp0tools\qpk_cli.ydv" --ir-backend -o "%~dp0bin\qpk.exe"
if %ERRORLEVEL% NEQ 0 exit /b %ERRORLEVEL%
echo [SUCCESS] Qadav native compiler and developer tools built in bin\
