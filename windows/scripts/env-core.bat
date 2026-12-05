@echo off
rem Configure or remove the rust-portable Windows user environment.
rem This is a pure batch implementation. It does not use Windows PowerShell.
rem Called by configure-env.bat and remove-env.bat.
rem Usage: call env-core.bat configure
rem        call env-core.bat remove

setlocal EnableExtensions DisableDelayedExpansion

set "MODE=%~1"
set "ENV_KEY=HKCU\Environment"
set "SEEN_FILE="

if /I "%MODE%"=="configure" goto :mode_ready
if /I "%MODE%"=="remove" goto :mode_ready
echo [rust-portable] ERROR: env-core.bat needs "configure" or "remove".
exit /b 2

:mode_ready
for %%I in ("%~dp0..") do set "WINDOWS_DIR=%%~fI"
for %%I in ("%~dp0..\..") do set "ROOT=%%~fI"

rem Prefer the Windows 8.3 short path. WinLibs GCC still uses its long
rem installation path for optional files, so a path without spaces is safest.
set "WINDOWS_ENV_DIR=%WINDOWS_DIR%"
if defined RUST_PORTABLE_DISABLE_SHORT_PATH goto :short_path_ready
if "%WINDOWS_DIR%"=="%WINDOWS_DIR: =%" goto :short_path_ready
for %%I in ("%WINDOWS_DIR%") do set "WINDOWS_ENV_DIR=%%~sI"
:short_path_ready
if "%WINDOWS_ENV_DIR%"=="%WINDOWS_ENV_DIR: =%" goto :short_path_ok
if /I not "%MODE%"=="configure" goto :short_path_ok
echo [rust-portable] WARNING: the package path contains spaces.
echo [rust-portable] Windows 8.3 short paths are not available on this volume.
echo [rust-portable] The toolchain uses the normal path. Builds can fail.
echo [rust-portable] A path without spaces is safer, for example D:\rust-portable.
:short_path_ok

set "CARGO_HOME=%WINDOWS_ENV_DIR%\cargo"
set "RUSTUP_HOME=%WINDOWS_ENV_DIR%\rustup"
set "MINGW_HOME=%WINDOWS_ENV_DIR%\toolchain\mingw64"
set "CARGO_BIN=%CARGO_HOME%\bin"
set "MINGW_BIN=%MINGW_HOME%\bin"
set "SHARED_DIR=%ROOT%\shared"

if /I not "%MODE%"=="configure" goto :preflight_done

echo [rust-portable] Configuring Windows user environment for: "%ROOT%"
echo.

if "%ROOT%"=="" goto :error_incomplete
if not exist "%CARGO_BIN%\rustc.exe" goto :error_incomplete
if not exist "%CARGO_BIN%\cargo.exe" goto :error_incomplete
if not exist "%CARGO_BIN%\rustup.exe" goto :error_incomplete
if not exist "%MINGW_BIN%\gcc.exe" goto :error_incomplete
if not exist "%SHARED_DIR%\examples\hello\Cargo.toml" goto :error_incomplete
if not exist "%SHARED_DIR%\tests\smoke.c" goto :error_incomplete

set "TOOLCHAIN_FOUND="
for /d %%D in ("%RUSTUP_HOME%\toolchains\*") do if exist "%%D\bin\rustc.exe" set "TOOLCHAIN_FOUND=1"
if not defined TOOLCHAIN_FOUND goto :error_toolchain
goto :preflight_done

:preflight_done
if /I not "%MODE%"=="remove" goto :header_done
echo [rust-portable] Removing Windows user environment for: "%ROOT%"
echo.
:header_done

rem Read the previous install location so a moved package is cleaned up too.
set "ENV_NAME=RUST_PORTABLE_HOME"
call :read_env
call :normalize_value
set "OLD_MARKER=%ENV_VALUE%"

set "REMOVE_LIST="%CARGO_BIN%" "%MINGW_BIN%" "%ROOT%\cargo\bin" "%ROOT%\toolchain\mingw64\bin""
if defined OLD_MARKER set "REMOVE_LIST=%REMOVE_LIST% "%OLD_MARKER%\cargo\bin" "%OLD_MARKER%\toolchain\mingw64\bin" "%OLD_MARKER%\windows\cargo\bin" "%OLD_MARKER%\windows\toolchain\mingw64\bin""
set "REMOVE_LIST=%REMOVE_LIST% "%WINDOWS_DIR%\cargo\bin" "%WINDOWS_DIR%\toolchain\mingw64\bin""
if /I not "%WINDOWS_ENV_DIR%"=="%WINDOWS_DIR%" set "REMOVE_LIST=%REMOVE_LIST% "%WINDOWS_ENV_DIR%\cargo\bin" "%WINDOWS_ENV_DIR%\toolchain\mingw64\bin""

rem Read the current user PATH. Quotes are not valid inside Windows paths.
set "ENV_NAME=Path"
call :read_env
if defined ENV_READ_FAILED goto :error_path_too_long
set "PATH_TYPE=%ENV_TYPE%"
set "USER_PATH="
if defined ENV_VALUE set "USER_PATH=%ENV_VALUE:"=%"
if /I "%PATH_TYPE%"=="REG_SZ" goto :path_type_ready
set "PATH_TYPE=REG_EXPAND_SZ"
:path_type_ready

rem reg.exe cannot write a PATH that is close to the command-line limit.
rem Read up to 7900 characters, then enforce 7000 for the cleaned result.
if not defined USER_PATH goto :user_path_length_ok
if not "%USER_PATH:~7900,1%"=="" goto :error_path_too_long
:user_path_length_ok

set "SEEN_FILE=%TEMP%\rust-portable-env-%RANDOM%-%RANDOM%.txt"
if not defined TEMP set "SEEN_FILE=%USERPROFILE%\rust-portable-env-%RANDOM%-%RANDOM%.txt"
del "%SEEN_FILE%" >nul 2>&1
set "KEPT_PATH="
set "REST=%USER_PATH%"

:path_loop
if not defined REST goto :path_loop_done
set "TOKEN_FOUND="
for /f "tokens=1,* delims=;" %%A in ("%REST%") do (
    set "ENTRY=%%A"
    set "REST=%%B"
    set "TOKEN_FOUND=1"
)
if not defined TOKEN_FOUND goto :path_loop_done
set "ENV_VALUE=%ENTRY%"
call :normalize_value
set "ENTRY=%ENV_VALUE%"
if not defined ENTRY goto :path_loop

for %%R in (%REMOVE_LIST%) do if /I "%ENTRY%"=="%%~R" goto :path_loop

if not exist "%SEEN_FILE%" goto :path_add
findstr /i /l /c:";%ENTRY%;" "%SEEN_FILE%" >nul 2>&1
if not errorlevel 1 goto :path_loop

:path_add
if not defined KEPT_PATH goto :kept_path_length_ok
if not "%KEPT_PATH:~6900,1%"=="" goto :error_path_too_long
:kept_path_length_ok
if not "%ENTRY:~1000,1%"=="" goto :error_path_too_long

set "KEPT_PATH=%KEPT_PATH%;%ENTRY%"
<nul set /p "=;%ENTRY%;" >>"%SEEN_FILE%"
goto :path_loop

:path_loop_done
del "%SEEN_FILE%" >nul 2>&1
if defined KEPT_PATH set "KEPT_PATH=%KEPT_PATH:~1%"

if /I "%MODE%"=="remove" goto :remove_mode

rem Put this package's toolchains first, then keep the rest of the user PATH.
set "NEW_PATH=%CARGO_BIN%;%MINGW_BIN%"
if defined KEPT_PATH set "NEW_PATH=%NEW_PATH%;%KEPT_PATH%"
if not "%NEW_PATH:~7000,1%"=="" goto :error_path_too_long

reg add "%ENV_KEY%" /v Path /t %PATH_TYPE% /d "%NEW_PATH%" /f >nul
if errorlevel 1 goto :error_write
reg add "%ENV_KEY%" /v CARGO_HOME /t REG_SZ /d "%CARGO_HOME%" /f >nul
if errorlevel 1 goto :error_write
reg add "%ENV_KEY%" /v RUSTUP_HOME /t REG_SZ /d "%RUSTUP_HOME%" /f >nul
if errorlevel 1 goto :error_write
reg add "%ENV_KEY%" /v MINGW_HOME /t REG_SZ /d "%MINGW_HOME%" /f >nul
if errorlevel 1 goto :error_write
reg add "%ENV_KEY%" /v RUST_PORTABLE_HOME /t REG_SZ /d "%ROOT%" /f >nul
if errorlevel 1 goto :error_write

rem setx broadcasts WM_SETTINGCHANGE so Explorer and new terminals see the change.
setx RUST_PORTABLE_HOME "%ROOT%" >nul 2>&1
rem setx stores a value containing % as REG_EXPAND_SZ; keep the plain value.
reg add "%ENV_KEY%" /v RUST_PORTABLE_HOME /t REG_SZ /d "%ROOT%" /f >nul
if errorlevel 1 goto :error_write
rem Best-effort refresh for systems where setx is unavailable or restricted.
rundll32.exe user32.dll,UpdatePerUserSystemParameters >nul 2>&1

echo [rust-portable] Windows user environment configured (no administrator rights required).
echo   User environment variables written to HKCU\Environment:
call :print_written_values
if defined OLD_MARKER if /I not "%OLD_MARKER%"=="%ROOT%" echo   Previous portable location removed from PATH: "%OLD_MARKER%"
exit /b 0

:remove_mode
if defined KEPT_PATH goto :remove_write_path
reg delete "%ENV_KEY%" /v Path /f >nul 2>&1
goto :remove_path_done

:remove_write_path
reg add "%ENV_KEY%" /v Path /t %PATH_TYPE% /d "%KEPT_PATH%" /f >nul
if errorlevel 1 goto :error_write

:remove_path_done
set "REMOVED_VARS="

set "ENV_NAME=CARGO_HOME"
set "EXPECTED="%ROOT%\windows\cargo" "%ROOT%\cargo" "%WINDOWS_DIR%\cargo" "%WINDOWS_ENV_DIR%\cargo""
if defined OLD_MARKER set "EXPECTED=%EXPECTED% "%OLD_MARKER%\windows\cargo" "%OLD_MARKER%\cargo""
call :remove_var

set "ENV_NAME=RUSTUP_HOME"
set "EXPECTED="%ROOT%\windows\rustup" "%ROOT%\rustup" "%WINDOWS_DIR%\rustup" "%WINDOWS_ENV_DIR%\rustup""
if defined OLD_MARKER set "EXPECTED=%EXPECTED% "%OLD_MARKER%\windows\rustup" "%OLD_MARKER%\rustup""
call :remove_var

set "ENV_NAME=MINGW_HOME"
set "EXPECTED="%ROOT%\windows\toolchain\mingw64" "%ROOT%\toolchain\mingw64" "%WINDOWS_DIR%\toolchain\mingw64" "%WINDOWS_ENV_DIR%\toolchain\mingw64""
if defined OLD_MARKER set "EXPECTED=%EXPECTED% "%OLD_MARKER%\windows\toolchain\mingw64" "%OLD_MARKER%\toolchain\mingw64""
call :remove_var

set "ENV_NAME=RUST_PORTABLE_HOME"
set "EXPECTED="%ROOT%""
if defined OLD_MARKER set "EXPECTED=%EXPECTED% "%OLD_MARKER%""
call :remove_var

set "ENV_NAME=RUST_PORTABLE_WINDOWS_DIR"
set "EXPECTED="%ROOT%\windows""
if defined OLD_MARKER set "EXPECTED=%EXPECTED% "%OLD_MARKER%\windows""
call :remove_var

rem Refresh Explorer's environment. New processes started from Explorer then
rem see the cleaned variables without signing out.
rundll32.exe user32.dll,UpdatePerUserSystemParameters >nul 2>&1

echo [rust-portable] Windows user environment cleaned.
if defined REMOVED_VARS echo   Removed variables: %REMOVED_VARS%
if not defined REMOVED_VARS echo   No rust-portable variables were set for this package.
if defined KEPT_PATH echo   User PATH now: "%KEPT_PATH%"
if not defined KEPT_PATH echo   The user Path value is now empty.
echo   PATH entries for this package were removed.
exit /b 0

:error_incomplete
echo [rust-portable] ERROR: the portable package is incomplete.
echo [rust-portable] Expected files under "%ROOT%\windows" and "%ROOT%\shared" were not found.
echo [rust-portable] The package was not extracted completely or was moved incorrectly.
exit /b 1

:error_toolchain
echo [rust-portable] ERROR: the bundled Windows Rust toolchain was not found under:
echo [rust-portable]   "%RUSTUP_HOME%\toolchains"
echo [rust-portable] The package is incomplete.
exit /b 1

:error_path_too_long
if defined SEEN_FILE del "%SEEN_FILE%" >nul 2>&1
echo [rust-portable] ERROR: the user PATH is too long for this installer (limit: 7000 characters).
echo [rust-portable] Remove unused entries from the user PATH and run this script again.
if /I not "%MODE%"=="configure" goto :error_path_too_long_remove
echo [rust-portable] You can also set these user environment variables manually:
call :print_manual_configure
exit /b 1

:error_path_too_long_remove
echo [rust-portable] To remove this package manually, delete these entries from the user PATH:
for %%R in (%REMOVE_LIST%) do echo     "%%~R"
echo [rust-portable] Then delete these user variables if they exist:
echo     CARGO_HOME RUSTUP_HOME MINGW_HOME RUST_PORTABLE_HOME RUST_PORTABLE_WINDOWS_DIR
call :print_editor_hint
exit /b 1

:error_write
if defined SEEN_FILE del "%SEEN_FILE%" >nul 2>&1
echo [rust-portable] ERROR: failed to write the user environment variables.
if /I not "%MODE%"=="configure" goto :error_write_remove
echo [rust-portable] Set these user environment variables manually:
call :print_manual_configure
exit /b 1

:error_write_remove
echo [rust-portable] Set the user PATH to this value manually:
if defined KEPT_PATH echo     "%KEPT_PATH%"
if not defined KEPT_PATH echo     (delete the user Path variable)
echo [rust-portable] Then delete these user variables if they exist:
echo     CARGO_HOME RUSTUP_HOME MINGW_HOME RUST_PORTABLE_HOME RUST_PORTABLE_WINDOWS_DIR
call :print_editor_hint
exit /b 1

:print_written_values
echo     CARGO_HOME          = "%CARGO_HOME%"
echo     RUSTUP_HOME         = "%RUSTUP_HOME%"
echo     MINGW_HOME          = "%MINGW_HOME%"
echo     RUST_PORTABLE_HOME  = "%ROOT%"
if /I not "%WINDOWS_ENV_DIR%"=="%WINDOWS_DIR%" echo     Short path alias    = "%WINDOWS_ENV_DIR%"
echo     PATH                = "%NEW_PATH%"
exit /b 0

:print_manual_configure
echo     CARGO_HOME          = "%CARGO_HOME%"
echo     RUSTUP_HOME         = "%RUSTUP_HOME%"
echo     MINGW_HOME          = "%MINGW_HOME%"
echo     RUST_PORTABLE_HOME  = "%ROOT%"
echo     Prepend these entries to the user PATH:
echo       "%CARGO_BIN%"
echo       "%MINGW_BIN%"
call :print_editor_hint
exit /b 0

:print_editor_hint
echo   Open the environment variables editor with:
echo     Win+R, then run "control sysdm.cpl,EditEnvironmentVariables"
exit /b 0

rem ---------------------------------------------------------------------------
rem Helpers
rem ---------------------------------------------------------------------------

:read_env
rem Reads ENV_KEY\ENV_NAME into ENV_TYPE and ENV_VALUE.
rem Sets ENV_READ_FAILED when the value exists but cmd could not parse it.
set "ENV_TYPE="
set "ENV_VALUE="
set "ENV_READ_FAILED="
for /f "tokens=2,*" %%A in ('reg query "%ENV_KEY%" /v %ENV_NAME% 2^>nul') do (
    set "ENV_TYPE=%%A"
    set "ENV_VALUE=%%B"
)
if /I "%ENV_TYPE%"=="REG_SZ" goto :read_env_parsed
if /I "%ENV_TYPE%"=="REG_EXPAND_SZ" goto :read_env_parsed
set "ENV_TYPE="
:read_env_parsed
if defined ENV_VALUE exit /b 0

rem A missing or empty value is normal. A value that exists with data but
rem produced no ENV_VALUE was too long for the command line.
reg query "%ENV_KEY%" /v %ENV_NAME% >nul 2>&1
if errorlevel 1 exit /b 0
reg query "%ENV_KEY%" /v %ENV_NAME% 2>nul | findstr /r /c:"REG_[A-Z_]* *$" >nul
if errorlevel 1 set "ENV_READ_FAILED=1"
exit /b 0

:normalize_value
rem Trims quotes, spaces, and trailing backslashes from ENV_VALUE.
rem Drive roots such as C:\ are preserved.
if not defined ENV_VALUE exit /b 0
set "ENV_VALUE=%ENV_VALUE:"=%"
:normalize_left
if not defined ENV_VALUE exit /b 0
if not "%ENV_VALUE:~0,1%"==" " goto :normalize_right
set "ENV_VALUE=%ENV_VALUE:~1%"
goto :normalize_left
:normalize_right
if not defined ENV_VALUE exit /b 0
if not "%ENV_VALUE:~-1%"==" " goto :normalize_slash
set "ENV_VALUE=%ENV_VALUE:~0,-1%"
goto :normalize_right
:normalize_slash
if not defined ENV_VALUE exit /b 0
if not "%ENV_VALUE:~-1%"=="\" exit /b 0
if "%ENV_VALUE:~1,1%"==":" if "%ENV_VALUE:~2,1%"=="\" if "%ENV_VALUE:~3,1%"=="" exit /b 0
set "ENV_VALUE=%ENV_VALUE:~0,-1%"
goto :normalize_slash

:remove_var
rem Deletes ENV_NAME when its value is one of the EXPECTED package paths.
set "ENV_TYPE="
set "ENV_VALUE="
call :read_env
call :normalize_value
if not defined ENV_VALUE exit /b 0
for %%R in (%EXPECTED%) do if /I "%ENV_VALUE%"=="%%~R" goto :remove_var_delete
exit /b 0
:remove_var_delete
reg delete "%ENV_KEY%" /v %ENV_NAME% /f >nul 2>&1
if errorlevel 1 exit /b 0
if defined REMOVED_VARS set "REMOVED_VARS=%REMOVED_VARS% %ENV_NAME%"
if not defined REMOVED_VARS set "REMOVED_VARS=%ENV_NAME%"
exit /b 0
