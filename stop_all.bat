@echo off
setlocal DisableDelayedExpansion
title zzBuddy Stopper

:: ============================================================
:: zzBuddy All-Services Stopper
:: Stops: Godot -> Web -> Backend -> Ollama
:: ============================================================

set "BACKEND_PORT=3001"
set "WEB_PORT=3000"
set "OLLAMA_PORT=11500"

echo ============================================
echo   zzBuddy Services Stopper
echo ============================================
echo.

:: Only matching launchers for this checkout are eligible. Never stop by port.
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -File "%~dp0zzbuddy-service.ps1" -Action Stop
set "STOP_RESULT=%errorlevel%"
if not "%STOP_RESULT%"=="0" echo   [WARN] Could not verify or stop every project launcher.
timeout /t 2 /nobreak >nul 2>&1

:: Verify
set "all_ok=1"
call :check_port %BACKEND_PORT% b
call :check_port %WEB_PORT% w
call :check_port %OLLAMA_PORT% o
if "%b%"=="1" set "all_ok=0"
if "%w%"=="1" set "all_ok=0"
if "%o%"=="1" set "all_ok=0"

echo.
echo ============================================
if "%all_ok%"=="1" goto :stop_ok
echo   [!] Some ports still in use:
if "%b%"=="1" echo       - Port %BACKEND_PORT% (backend)
if "%w%"=="1" echo       - Port %WEB_PORT% (web)
if "%o%"=="1" echo       - Port %OLLAMA_PORT% (ollama)
echo       The port check is informational. Unrelated services are left running.
goto :stop_done
:stop_ok
if "%STOP_RESULT%"=="0" echo   Project launcher check complete. Service ports are free.
:stop_done
echo ============================================
echo.
if not defined CALLED_FROM_IDE pause
exit /b %STOP_RESULT%

:: ============================================================
:: :check_port  %1=port  %2=outvar (0=free, 1=in use)
:: ============================================================
:check_port
set "%~2=0"
for /f "tokens=5" %%p in ('netstat -ano -p tcp ^| findstr ":%~1 " ^| findstr "LISTENING" 2^>nul') do (
    set "%~2=1"
)
goto :eof
