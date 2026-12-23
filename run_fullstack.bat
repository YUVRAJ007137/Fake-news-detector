@echo off
setlocal EnableExtensions

REM ============================================================
REM  Fake News project launcher
REM  - Finds project root
REM  - Sets up backend venv + dependencies
REM  - Sets up frontend dependencies (runs npm install for first-time runners)
REM  - Initializes database if missing
REM  - Starts backend and frontend in separate windows
REM ============================================================

REM ---- Minimum Python version (3.x) ----
set "MIN_PY_MINOR=12"

REM ---- Resolve project root from script location ----
set "PROJECT_ROOT=%~dp0"

if exist "%PROJECT_ROOT%frontend" if exist "%PROJECT_ROOT%backend" goto :root_ok
if exist "%PROJECT_ROOT%current\current\frontend" if exist "%PROJECT_ROOT%current\current\backend" (
    set "PROJECT_ROOT=%PROJECT_ROOT%current\current\"
    goto :root_ok
)

echo [ERROR] Could not locate frontend and backend folders.
echo Place this file in the project root, or keep the current\current structure.
pause
exit /b 1

:root_ok
set "BACKEND_DIR=%PROJECT_ROOT%backend"
set "FRONTEND_DIR=%PROJECT_ROOT%frontend"
set "VENV_DIR=%BACKEND_DIR%\.venv"
set "VENV_PY=%VENV_DIR%\Scripts\python.exe"

echo Using project root: %PROJECT_ROOT%
echo.

REM ---- Check Node / npm ----
set "NPM_CMD="
where npm.cmd >nul 2>&1
if not errorlevel 1 (
    set "NPM_CMD=npm.cmd"
) else (
    where npm >nul 2>&1
    if not errorlevel 1 (
        set "NPM_CMD=npm"
    )
)

if not defined NPM_CMD (
    echo [ERROR] Node.js/NPM not found in PATH. Install Node.js LTS and retry.
    pause
    exit /b 1
)

REM ---- Find Python ----
set "PY_CMD="
where py >nul 2>&1
if not errorlevel 1 set "PY_CMD=py -3"
if not defined PY_CMD (
    where python >nul 2>&1
    if not errorlevel 1 set "PY_CMD=python"
)
if not defined PY_CMD (
    echo [ERROR] Python 3 not found in PATH. Install Python 3.%MIN_PY_MINOR%+ and retry.
    pause
    exit /b 1
)

REM ---- Check Python version (only needed when creating the venv) ----
if not exist "%VENV_PY%" (
    %PY_CMD% -c "import sys; sys.exit(0 if sys.version_info >= (3, %MIN_PY_MINOR%) else 1)" >nul 2>&1
    if errorlevel 1 (
        echo [ERROR] Python 3.%MIN_PY_MINOR% or newer is required.
        %PY_CMD% --version
        pause
        exit /b 1
    )

    echo [SETUP] Creating backend virtual environment...
    %PY_CMD% -m venv "%VENV_DIR%"
    if errorlevel 1 (
        echo [ERROR] Failed to create virtual environment.
        pause
        exit /b 1
    )
)

if not exist "%VENV_PY%" (
    echo [ERROR] Virtual environment python not found at:
    echo         %VENV_PY%
    pause
    exit /b 1
)

REM ---- Backend dependencies ----
"%VENV_PY%" -c "import flask, flask_cors, flask_sqlalchemy, flask_jwt_extended, sklearn, pandas, numpy, joblib, nltk, google.genai, pypdf, docx" >nul 2>&1
if errorlevel 1 (
    echo [SETUP] Backend dependencies missing. Installing from requirements.txt...
    if not exist "%BACKEND_DIR%\requirements.txt" (
        echo [ERROR] requirements.txt not found in backend folder.
        pause
        exit /b 1
    )
    "%VENV_PY%" -m pip install -r "%BACKEND_DIR%\requirements.txt"
    if errorlevel 1 (
        echo [ERROR] Failed to install backend requirements.
        pause
        exit /b 1
    )
) else (
    echo [OK] Backend dependencies already installed.
)

REM ---- NLTK data (quick no-op if already present) ----
"%VENV_PY%" -m nltk.downloader -q punkt punkt_tab stopwords wordnet >nul 2>&1

REM ---- Frontend dependencies (first-time runners) ----
set "DO_NPM_INSTALL=0"
if not exist "%FRONTEND_DIR%\node_modules" set "DO_NPM_INSTALL=1"
if not exist "%FRONTEND_DIR%\node_modules\vite" set "DO_NPM_INSTALL=1"
if /i "%~1"=="--install" set "DO_NPM_INSTALL=1"
if /i "%~1"=="install" set "DO_NPM_INSTALL=1"
if /i "%~1"=="-i" set "DO_NPM_INSTALL=1"

if "%DO_NPM_INSTALL%"=="1" (
    echo [SETUP] First-time setup detected: Frontend dependencies missing.
    echo [SETUP] Running 'npm install' inside: "%FRONTEND_DIR%"
    pushd "%FRONTEND_DIR%"
    call %NPM_CMD% install
    if errorlevel 1 (
        popd
        echo [ERROR] Failed to install frontend dependencies via 'npm install'.
        echo Please ensure you have an active internet connection and valid Node.js installation.
        pause
        exit /b 1
    )
    popd
    echo [OK] Frontend dependencies installed successfully.
) else (
    echo [OK] Frontend dependencies already installed.
)

REM ---- Database initialization (first-time runners) ----
if not exist "%BACKEND_DIR%\fake_news_dev.db" (
    if exist "%PROJECT_ROOT%database\init_db.py" (
        echo [SETUP] First-time setup detected: Initializing database...
        "%VENV_PY%" "%PROJECT_ROOT%database\init_db.py"
        if errorlevel 1 (
            echo [WARNING] Database initialization returned non-zero status.
        ) else (
            echo [OK] Database initialized and seeded successfully.
        )
    )
)

REM ---- Launch ----
echo.
echo Starting backend and frontend in separate windows...

start "Fake News Backend" /D "%BACKEND_DIR%" cmd /k ""%VENV_PY%" app.py"

timeout /t 3 /nobreak >nul

start "Fake News Frontend" /D "%FRONTEND_DIR%" cmd /k "%NPM_CMD% run dev"

echo.
echo Done. Backend and frontend windows were launched.
echo Close those windows to stop the servers.
endlocal
exit /b 0
