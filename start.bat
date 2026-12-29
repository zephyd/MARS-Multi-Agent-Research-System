@echo off
REM One-command start for a source checkout (Windows).
REM   start.bat                            install on first run, then start the workbench and open the browser
REM   set MARS_APP_PORT=9000 && start.bat  start on a custom port (CMD)
REM   $env:MARS_APP_PORT=9000; .\start.bat start on a custom port (PowerShell)
REM First run creates .venv, installs mars-core and mars-app, and copies the example model config to local\models.yaml.

setlocal EnableExtensions
cd /d "%~dp0"
set "ROOT=%CD%"

if defined MARS_APP_PORT (
    set "PORT=%MARS_APP_PORT%"
) else (
    set "PORT=8775"
)
set "URL=http://127.0.0.1:%PORT%"

curl.exe -s -m 2 -o nul "%URL%/api/health" >nul 2>&1
if not errorlevel 1 (
    echo MARS is already running at %URL%
    start "" "%URL%"
    exit /b 0
)

set "PY="
for %%c in (python "py -3.13" "py -3.12" "py -3.11" "py -3" python3) do (
    if not defined PY (
        %%~c -c "import sys; sys.exit(sys.version_info < (3, 11))" >nul 2>&1
        if not errorlevel 1 set "PY=%%~c"
    )
)
if not defined PY (
    echo Python 3.11 or newer is required.
    exit /b 1
)

where git >nul 2>&1
if errorlevel 1 (
    echo Git is required.
    exit /b 1
)

set "VENV_PY=.venv\Scripts\python.exe"
if not exist "%VENV_PY%" (
    call :create_venv || exit /b 1
)

"%VENV_PY%" -c "import mars, mars_app, uvicorn" >nul 2>&1
if errorlevel 1 (
    echo Installing MARS ^(a few minutes on first run^)
    where uv >nul 2>&1
    if not errorlevel 1 (
        uv pip install --python "%VENV_PY%" -e .\mars-core -e .\mars-app || exit /b 1
    ) else (
        "%VENV_PY%" -m pip install --upgrade pip || exit /b 1
        "%VENV_PY%" -m pip install -e .\mars-core -e .\mars-app || exit /b 1
    )
)

if not exist "local" mkdir "local"
if not exist "local\models.yaml" (
    copy /y "mars-core\configs\models.example.yaml" "local\models.yaml" >nul || exit /b 1
    echo Created local\models.yaml from the example. Fill in your models on the Model connection page.
)

if not defined MARS_MODELS_CONFIG set "MARS_MODELS_CONFIG=%ROOT%\local\models.yaml"
if not defined MARS_APP_DATA set "MARS_APP_DATA=%ROOT%\local\app-data"
call :setup_windows_runtime

echo Starting MARS at %URL%  ^(Ctrl+C to stop^)
start "" /b powershell -NoProfile -Command "for ($i = 0; $i -lt 60; $i++) { Start-Sleep -Seconds 1; try { $null = Invoke-WebRequest -Uri '%URL%/api/health' -TimeoutSec 2 -UseBasicParsing; Start-Process '%URL%'; break } catch {} }"
"%VENV_PY%" -m uvicorn mars_app.main:app --app-dir mars-app/server --host 127.0.0.1 --port "%PORT%"
exit /b %ERRORLEVEL%

:setup_windows_runtime
if not defined MARS_CODINGAGENT_COMMAND (
    set "NODE_EXE="
    for /f "delims=" %%n in ('where node 2^>nul') do if not defined NODE_EXE set "NODE_EXE=%%n"
    set "ZCODE_CJS="
    for %%z in (
        "D:\Program Files\ZCode\resources\glm\zcode.cjs"
        "%ProgramFiles%\ZCode\resources\glm\zcode.cjs"
        "%LOCALAPPDATA%\Programs\ZCode\resources\glm\zcode.cjs"
    ) do (
        if not defined ZCODE_CJS if exist "%%~z" set "ZCODE_CJS=%%~z"
    )
    if defined NODE_EXE if defined ZCODE_CJS call :set_codingagent_env
)
if not defined MARS_SANDBOX_COMMAND (
    if exist "%ROOT%\mars-deploy\sandbox\mars_sandbox.py" call :set_sandbox_env
)
if not defined GIT_CONFIG_COUNT (
    set "GIT_CONFIG_COUNT=1"
    set "GIT_CONFIG_KEY_0=safe.directory"
    set "GIT_CONFIG_VALUE_0=*"
)
if not defined PYTHONUTF8 set "PYTHONUTF8=1"
exit /b 0

:set_codingagent_env
set "MARS_CODINGAGENT_COMMAND=["%NODE_EXE:\=/%", "%ZCODE_CJS:\=/%"]"
exit /b 0

:set_sandbox_env
set "VENV_ABS=%ROOT%\.venv\Scripts\python.exe"
set "SANDBOX_PY=%ROOT%\mars-deploy\sandbox\mars_sandbox.py"
set "MARS_SANDBOX_COMMAND=["%VENV_ABS:\=/%", "%SANDBOX_PY:\=/%"]"
exit /b 0

:create_venv
set "PY_VER="
for /f "delims=" %%v in ('%PY% --version 2^>^&1') do set "PY_VER=%%v"
echo First run: creating .venv with %PY_VER%
%PY% -m venv .venv
exit /b %ERRORLEVEL%
