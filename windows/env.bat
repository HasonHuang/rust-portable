@echo off
rem Activate the portable Rust environment for Windows in the CURRENT cmd session.
rem Usage: call windows\env.bat

set "RUST_PORTABLE_WINDOWS_DIR=%~dp0"
if "%RUST_PORTABLE_WINDOWS_DIR:~-1%"=="\" set "RUST_PORTABLE_WINDOWS_DIR=%RUST_PORTABLE_WINDOWS_DIR:~0,-1%"
for %%I in ("%RUST_PORTABLE_WINDOWS_DIR%\..") do set "RUST_PORTABLE_HOME=%%~fI"

rem Prefer the Windows 8.3 short path. WinLibs GCC still uses its long
rem installation path for optional files, so a path without spaces is safest.
set "RUST_PORTABLE_WINDOWS_ENV_DIR=%RUST_PORTABLE_WINDOWS_DIR%"
if defined RUST_PORTABLE_DISABLE_SHORT_PATH goto :short_path_ready
if "%RUST_PORTABLE_WINDOWS_DIR%"=="%RUST_PORTABLE_WINDOWS_DIR: =%" goto :short_path_ready
for %%I in ("%RUST_PORTABLE_WINDOWS_DIR%") do set "RUST_PORTABLE_WINDOWS_ENV_DIR=%%~sI"
:short_path_ready
if "%RUST_PORTABLE_WINDOWS_ENV_DIR%"=="%RUST_PORTABLE_WINDOWS_ENV_DIR: =%" goto :short_path_ok
echo [rust-portable] WARNING: the package path contains spaces.
echo [rust-portable] Windows 8.3 short paths are not available on this volume.
echo [rust-portable] The toolchain uses the normal path. Builds can fail.
echo [rust-portable] A path without spaces is safer, for example D:\rust-portable.
:short_path_ok

set "CARGO_HOME=%RUST_PORTABLE_WINDOWS_ENV_DIR%\cargo"
set "RUSTUP_HOME=%RUST_PORTABLE_WINDOWS_ENV_DIR%\rustup"
set "MINGW_HOME=%RUST_PORTABLE_WINDOWS_ENV_DIR%\toolchain\mingw64"
set "RUST_PORTABLE_SHARED=%RUST_PORTABLE_HOME%\shared"

rem Avoid growing PATH when this file is called repeatedly in one shell.
if /I not "%RUST_PORTABLE_ENV%"=="%RUST_PORTABLE_WINDOWS_DIR%" (
    set "PATH=%CARGO_HOME%\bin;%MINGW_HOME%\bin;%PATH%"
    set "RUST_PORTABLE_ENV=%RUST_PORTABLE_WINDOWS_DIR%"
)

if not exist "%CARGO_HOME%\bin\rustc.exe" (
    echo [rust-portable] ERROR: windows\cargo\bin\rustc.exe was not found.
    echo [rust-portable] The package is incomplete or was moved incorrectly.
    exit /b 1
)

set "RUST_PORTABLE_TOOLCHAIN_FOUND="
for /d %%D in ("%RUSTUP_HOME%\toolchains\*") do (
    if exist "%%D\bin\rustc.exe" set "RUST_PORTABLE_TOOLCHAIN_FOUND=1"
)
if not defined RUST_PORTABLE_TOOLCHAIN_FOUND (
    echo [rust-portable] ERROR: the bundled Windows Rust toolchain was not found.
    echo [rust-portable] The package is incomplete.
    exit /b 1
)

if not exist "%MINGW_HOME%\bin\gcc.exe" (
    echo [rust-portable] ERROR: MinGW gcc.exe was not found.
    echo [rust-portable] The package is incomplete.
    exit /b 1
)

echo [rust-portable] Windows environment activated: %RUST_PORTABLE_HOME%
exit /b 0
