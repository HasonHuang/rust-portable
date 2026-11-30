@echo off
setlocal EnableExtensions

pushd "%~dp0"
if errorlevel 1 (
    echo [rust-portable] ERROR: cannot open the package directory.
    if /I not "%~1"=="--no-pause" pause
    exit /b 1
)

if not exist "scripts\env-core.bat" (
    echo [rust-portable] ERROR: windows\scripts\env-core.bat was not found.
    echo [rust-portable] The package is incomplete.
    popd
    if /I not "%~1"=="--no-pause" pause
    exit /b 1
)

call "scripts\env-core.bat" configure
set "RC=%ERRORLEVEL%"
popd

if not "%RC%"=="0" (
    echo.
    echo [rust-portable] FAILED. See the error above.
    if /I not "%~1"=="--no-pause" pause
    exit /b %RC%
)

echo.
echo [rust-portable] Done. Open a NEW terminal (and restart VS Code or your IDE)
echo [rust-portable] and run: rustc --version
echo [rust-portable] You can also double-click windows\open-shell.bat.
if /I not "%~1"=="--no-pause" pause
exit /b 0
