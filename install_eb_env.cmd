:: DESCRIPTION
:: Installs a per-user cmd.exe AutoRun hook that prepends a curated list of
:: directories to PATH in every new cmd session. Copies _eb_env.cmd (which must
:: sit next to this script) into the install directory, merges path lists
:: into extra_paths.txt there, and registers the AutoRun value pointing at
:: the installed _eb_env.cmd.
::
:: Reads, from the directory it is run in (the current directory, %CD%):
:: - absolute_paths.txt, a list of absolute Windows paths, one per line.
:: - relative_paths.txt, a list of paths relative to the current directory,
::   one per line.
:: Both files accept blank lines and lines beginning with # as comments.
:: Surrounding quote marks around paths are optional. If either file is
:: absent, the installer notes this in its final output and adds nothing
:: from it.
::
:: Writes, to %USERPROFILE%\.cmdrc (or to the directory given as the first
:: argument):
:: - _eb_env.cmd, copied from the directory containing this script.
:: - extra_paths.txt, the merged, deduped list of paths to auto-preload:
::   the current directory, plus every existing directory named in
::   absolute_paths.txt and relative_paths.txt (the latter resolved against
::   the current directory). Entries already present in extra_paths.txt are
::   not added again; entries that do not correspond to existing directories
::   are skipped. Entries are never removed by this installer.
::
:: Also sets HKCU\Software\Microsoft\Command Processor\AutoRun to the quoted
:: path of the installed _eb_env.cmd, as a REG_EXPAND_SZ value. Does not touch
:: the System PATH, does not require administrative privileges, and does not
:: have the System PATH length ceiling. Re-running this script is safe: the
:: merge is idempotent and the registry value is overwritten with the same
:: value.
::
:: DEPENDENCIES
:: - Windows cmd.exe. No administrative privileges required.
:: - _eb_env.cmd in the same directory as this script.
::
:: USAGE
:: First run:
:: - open a cmd prompt to this directory, and:
:: - modify absolute_paths.txt to contain, one entry per line, full paths you
::   want this toolset to cause to be available in every run of the cmd
::   prompt.
:: - the same for relative_paths.txt, noting that these can be paths relative
::   to the directory root, and the installer will parse them to be full paths
:: - run install__eb_env.cmd (no administrative privileges needed)
:: This will cause the current directory and all paths in those text files to
:: be added to the install directory's extra_paths.txt file, which has all
:: paths that are auto-added to the cmd prompt now on every run of it.
:: To install to a directory other than
:: %USERPROFILE%\.cmdrc, pass that directory as the first argument:
::    install__eb_env.cmd D:\some\other\dir
:: Optional subsequent run:
:: Repeat the same steps but from any other project or repo where you have
:: source text files with paths similarly set up. The paths from those will be
:: added to the installed extra_paths.txt file.
:: To remove the AutoRun hook:
::    reg delete "HKCU\Software\Microsoft\Command Processor" /v AutoRun /f

:: CODE
@echo off
:: print feedback and exit if running as Administrator
net session >nul 2>&1
if not errorlevel 1 (
    echo ERROR: this script is being run with Administrator privelege, but:
    echo it should be installed per-user; run it as your normal user account.
    endlocal & exit /b 1
)

:: aktul all the script work yes
setlocal EnableDelayedExpansion

rem ---------- 0. Setup ----------
set "SRCDIR=%~dp0"
if "%SRCDIR:~-1%"=="\" set "SRCDIR=%SRCDIR:~0,-1%"

set "DESTDIR=%USERPROFILE%\.cmdrc"
if not "%~1"=="" set "DESTDIR=%~1"

set "SRCENV=%SRCDIR%\_eb_env.cmd"
if not exist "%SRCENV%" (
    echo ERROR: _eb_env.cmd not found next to this script:
    echo    "%SRCENV%"
    echo Installer cannot continue.
    endlocal & exit /b 1
)

echo Installing to: "%DESTDIR%"
if not exist "%DESTDIR%\" mkdir "%DESTDIR%" >nul 2>&1
if not exist "%DESTDIR%\" (
    echo ERROR: could not create "%DESTDIR%".
    endlocal & exit /b 1
)

rem ---------- 1. Copy _eb_env.cmd ----------
set "ENVCMD=%DESTDIR%\_eb_env.cmd"
copy /y "%SRCENV%" "%ENVCMD%" >nul
if errorlevel 1 (
    echo ERROR: failed to copy _eb_env.cmd to "%ENVCMD%".
    endlocal & exit /b 1
)
echo Wrote: "%ENVCMD%"

rem ---------- 2. Merge paths into extra_paths.txt ----------
set "MERGED=%DESTDIR%\extra_paths.txt"
if not exist "%MERGED%" type NUL > "%MERGED%"

rem  Count how many entries we add this run.
set /a ADDED=0

rem  Seed SEEN with existing entries, as a ;-padded string, for anchored tests.
set "SEEN=;"
for /f "usebackq tokens=* delims=" %%L in ("%MERGED%") do (
    set "X=%%~L"
    if not "!X!"=="" if not "!X:~0,1!"=="#" set "SEEN=!SEEN!;!X!;"
)

rem  2a. The current directory itself.
call :addIfNew "%CD%"

rem  2b. Absolute paths, if present.
set "AFILE=%CD%\absolute_paths.txt"
if exist "%AFILE%" (
    for /f "usebackq tokens=* delims=" %%L in ("%AFILE%") do (
        set "X=%%~L"
        if not "!X!"=="" if not "!X:~0,1!"=="#" call :addIfNew "!X!"
    )
) else (
    echo Note: no absolute_paths.txt in "%CD%" -- nothing added from it.
)

rem  2c. Relative paths, resolved against the current directory, if present.
set "RFILE=%CD%\relative_paths.txt"
if exist "%RFILE%" (
    for /f "usebackq tokens=* delims=" %%L in ("%RFILE%") do (
        set "X=%%~L"
        if not "!X!"=="" if not "!X:~0,1!"=="#" call :addIfNew "%CD%\!X!"
    )
) else (
    echo Note: no relative_paths.txt in "%CD%" -- nothing added from it.
)

if "%ADDED%"=="0" (
    echo Wrote: "%MERGED%" ^(0 new entries; existing file unchanged^)
) else if "%ADDED%"=="1" (
    echo Wrote: "%MERGED%" ^(1 new entry^)
) else (
    echo Wrote: "%MERGED%" ^(%ADDED% new entries^)
)

rem ---------- 3. Register AutoRun ----------
reg add "HKCU\Software\Microsoft\Command Processor" /v AutoRun ^
    /t REG_EXPAND_SZ /d "\"%ENVCMD%\"" /f >nul
if errorlevel 1 (
    echo ERROR: failed to set AutoRun registry value.
    endlocal & exit /b 1
)
echo Registered AutoRun: HKCU\Software\Microsoft\Command Processor\AutoRun

rem ---------- 4. Closing feedback ----------
echo.
echo Open a NEW cmd window to pick up the environment.
echo Verify with:
echo     echo %%PATH%%
echo     echo %%_ENV_EB_CMD_LOADED%%
endlocal & exit /b 0

rem ---------- helper: add a path to extra_paths.txt if not already seen ----------
:addIfNew
set "CAND=%~1"
rem  strip any trailing backslash (but keep "C:\")
if not "%CAND:~-1%"=="\" goto :ain_go
if "%CAND:~1,1%"==":" if "%CAND:~2%"=="" goto :ain_go
set "CAND=%CAND:~0,-1%"
:ain_go
rem  anchored duplicate test against SEEN (which is ;-padded)
set "T1=!SEEN:;%CAND%;=!"
if not "!T1!"=="!SEEN!" goto :ain_done
rem  require the directory to actually exist
if not exist "%CAND%\" goto :ain_done
>> "%MERGED%" echo %CAND%
set "SEEN=!SEEN!;!CAND!;"
set /a ADDED+=1
:ain_done
goto :eof