@echo off
setlocal DisableDelayedExpansion
title zzBuddy Launcher

:: ============================================================
:: zzBuddy All-Services Launcher
:: Starts: Ollama(LLM) + Go backend + Web frontend + Godot desktop pet
:: ============================================================

set "ROOT=%~dp0"
set "ROOT=%ROOT:~0,-1%"
set "SERVICE_HELPER=%ROOT%\zzbuddy-service.ps1"

set "BACKEND_PORT=3001"
set "WEB_PORT=3000"
set "OLLAMA_PORT=11500"
set "OLLAMA_EXE=%LOCALAPPDATA%\Programs\Ollama\ollama.exe"

:: Honor an explicit Godot location, otherwise look for it on PATH.
if not defined GODOT_EXE for %%G in (godot.exe Godot_v4.6.1-stable_win64.exe) do (
    if not defined GODOT_EXE if not "%%~$PATH:G"=="" set "GODOT_EXE=%%~$PATH:G"
)

echo ============================================
echo   zzBuddy Services Launcher
echo ============================================
echo.

:: --- [0] Check port conflicts ---
call :check_port %BACKEND_PORT% backend_inuse
call :check_port %WEB_PORT% web_inuse
if "%backend_inuse%"=="1" echo [WARN] Backend port %BACKEND_PORT% in use - skipping
if "%web_inuse%"=="1" echo [WARN] Web port %WEB_PORT% in use - skipping

:: --- [1] Ollama ---
call :check_port %OLLAMA_PORT% ollama_inuse
if "%ollama_inuse%"=="1" (
    echo [1/4] Ollama already running on port %OLLAMA_PORT%
) else (
    if exist "%OLLAMA_EXE%" (
        echo [1/4] Starting Ollama on port %OLLAMA_PORT% ...
        call :launch Ollama || exit /b 1
        call :wait_port %OLLAMA_PORT% 15
    ) else (
        echo [1/4] [SKIP] Ollama not found - install from https://ollama.com
    )
)

:: --- [2] Go backend (air) ---
if "%backend_inuse%"=="0" (
    echo [2/4] Starting Go backend with air on port %BACKEND_PORT% ...
    call :launch Backend || exit /b 1
    call :wait_health %BACKEND_PORT% 25
) else (
    echo [2/4] Checking service on port %BACKEND_PORT%
    call :wait_health %BACKEND_PORT% 1
)

:: --- [3] Web frontend (Next.js) ---
if "%web_inuse%"=="0" (
    echo [3/4] Starting Next.js on port %WEB_PORT% ...
    call :launch Web || exit /b 1
    call :wait_port %WEB_PORT% 30
) else (
    echo [3/4] Web frontend already running on port %WEB_PORT%
)

:: --- [4] Godot desktop pet ---
echo [4/4] Starting Desktop pet (Godot)...
if exist "%GODOT_EXE%" (
    call :launch Desktop || exit /b 1
    echo       Godot launch requested.
) else (
    echo       [SKIP] Godot not found - launch manually
)

:: --- Done ---
echo.
echo ============================================
echo   Startup checks finished.
echo ============================================
echo   Backend API : http://localhost:%BACKEND_PORT%
echo   Web UI      : http://localhost:%WEB_PORT%
echo   Ollama LLM  : http://localhost:%OLLAMA_PORT%
echo ============================================
echo.
echo Use stop_all.bat to stop services started by this project.
echo.
if not defined CALLED_FROM_IDE pause
exit /b 0

:launch
"%SystemRoot%\System32\WindowsPowerShell\v1.0\powershell.exe" -NoProfile -NonInteractive -File "%SERVICE_HELPER%" -Action Start -Service %~1
exit /b %errorlevel%

:: ============================================================
:: Subroutine: check_port
::   %1 = port number, %2 = output variable (0=free, 1=in use)
:: ============================================================
:check_port
set "%~2=0"
for /f "tokens=5" %%p in ('netstat -ano -p tcp ^| findstr ":%~1 " ^| findstr "LISTENING" 2^>nul') do (
    set "%~2=1"
)
exit /b 0

:: ============================================================
:: Subroutine: wait_port - wait for a port to be listening
::   %1 = port number, %2 = max seconds to wait
:: ============================================================
:wait_port
set "WP_PORT=%~1"
set "WP_MAX=%~2"
set "WP_CNT=0"
:wait_port_loop
if %WP_CNT% geq %WP_MAX% (
    echo       [WARN] Timeout waiting for port %WP_PORT%
    exit /b 1
)
netstat -ano -p tcp | findstr ":%WP_PORT% " | findstr "LISTENING" >nul 2>&1
if not errorlevel 1 (
    echo       OK - port %WP_PORT% is ready
    exit /b 0
)
set /a WP_CNT+=1
timeout /t 1 /nobreak >nul 2>&1
goto :wait_port_loop

:: ============================================================
:: Subroutine: wait_health - wait for backend health endpoint
::   %1 = port number, %2 = max seconds to wait
:: ============================================================
:wait_health
set "WH_PORT=%~1"
set "WH_MAX=%~2"
set "WH_CNT=0"
:wait_health_loop
if %WH_CNT% geq %WH_MAX% (
    echo       [WARN] Backend not responding after %WH_MAX%s
    exit /b 1
)
set "HTTP_STATUS=000"
for /f "delims=" %%s in ('curl.exe --silent --max-time 2 --output NUL --write-out "%%{http_code}" "http://127.0.0.1:%WH_PORT%/health" 2^>nul') do set "HTTP_STATUS=%%s"
if "%HTTP_STATUS%"=="503" (
    echo       [WARN] Backend is running but the database is unavailable.
    exit /b 0
)
if "%HTTP_STATUS%"=="200" (
    echo       OK - backend health check passed
    exit /b 0
)
set /a WH_CNT+=1
timeout /t 1 /nobreak >nul 2>&1
goto :wait_health_loop
