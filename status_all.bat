@echo off
setlocal enabledelayedexpansion

:: ============================================================
:: zzBuddy Service Status Check
:: ============================================================

set "BACKEND_PORT=3001"
set "WEB_PORT=3000"
set "OLLAMA_PORT=11500"

echo ============================================
echo   zzBuddy Service Status
echo ============================================
echo.

:: Ollama
call :check_port %OLLAMA_PORT% s
if "!s!"=="1" ( echo   Ollama LLM   [RUNNING]  :%OLLAMA_PORT% ) else ( echo   Ollama LLM   [STOPPED] )

:: Backend
call :check_port %BACKEND_PORT% s
if "!s!"=="1" ( echo   Backend API  [RUNNING]  :%BACKEND_PORT%  http://localhost:%BACKEND_PORT% ) else ( echo   Backend API  [STOPPED] )

:: Web
call :check_port %WEB_PORT% s
if "!s!"=="1" ( echo   Web UI       [RUNNING]  :%WEB_PORT%  http://localhost:%WEB_PORT% ) else ( echo   Web UI       [STOPPED] )

:: Godot
tasklist /FI "IMAGENAME eq godot.exe" 2>nul | findstr "godot.exe" >nul 2>&1
if !errorlevel! equ 0 ( echo   Desktop Pet  [RUNNING] ) else ( echo   Desktop Pet  [STOPPED] )

echo.
echo --------------------------------------------
if not defined CALLED_FROM_IDE pause
goto :eof

:: ============================================================
:: :check_port  %1=port  %2=outvar (0=free, 1=in use)
:: ============================================================
:check_port
set "%~2=0"
for /f "tokens=5" %%p in ('netstat -ano -p tcp ^| findstr ":%~1 " ^| findstr "LISTENING" 2^>nul') do (
    set "%~2=1"
)
goto :eof
