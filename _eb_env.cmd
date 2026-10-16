:: DESCRIPTION
:: AutoRun bootstrap for cmd.exe. Reads extra_paths.txt from the same
:: directory as this script, filters to entries that are existing
:: directories, dedupes them against the current PATH and against each
:: other, and prepends the survivors to PATH so they take precedence over
:: system paths. Silent, fast, no side effects beyond PATH in the current
:: process. Idempotent: safe to run more than once in the same process.
::
:: DEPENDENCIES
:: - Windows cmd.exe.
::
:: USAGE
:: Normally invoked via the per-user cmd.exe AutoRun registry value that
:: install_eb_env.cmd sets. To exercise it manually in the current session:
::    call "%USERPROFILE%\.cmdrc\_eb_env.cmd"
:: To bypass AutoRun for a single cmd launch:
::    cmd /d

@echo off
if defined _ENV_EB_CMD_LOADED exit /b 0
set "_ENV_EB_CMD_LOADED=1"
setlocal EnableDelayedExpansion

set "RCDIR=%~dp0"
set "EXTRAS=%RCDIR%extra_paths.txt"
if not exist "%EXTRAS%" (
    endlocal
    exit /b 0
)

set "PREPEND="
set "OLDPATH=%PATH%"
set "PADDED=;%PATH%;"

for /f "usebackq tokens=* delims=" %%P in ("%EXTRAS%") do (
    set "L=%%~P"

    rem Strip a UTF-8 BOM if it survived on the first line.
    if "!L:~0,3!"=="ï»¿" set "L=!L:~3!"

    rem Skip blanks and # comments.
    if not "!L!"=="" if not "!L:~0,1!"=="#" (

        rem Only consider entries that are existing directories.
        if exist "!L!\" call :tryPrepend
    )
)

rem Apply the prepend. Top-level line: !VAR! expanded at exec time.
if defined PREPEND set "PATH=!PREPEND:~1!;!OLDPATH!"

rem Propagate PATH out of setlocal. Top-level line: %PATH% is expanded
rem after the line above runs, so it captures the modified value.
endlocal & set "PATH=%PATH%"

exit /b 0

rem ---------- helper: queue a path if not already present ----------
rem Reachable only via 'call', so each invocation is re-parsed and %VAR%
rem inside it sees the current value. Uses !VAR:search=! for the
rem substitution; %OUTER:%INNER%=% does not work in cmd.
:tryPrepend
set "NEEDLE=;%L%;"

rem Skip if ;%L%; is already in the current PATH.
set "TEST=!PADDED:%NEEDLE%=!"
if not "!TEST!"=="!PADDED!" goto :tryPrepend_done

rem Skip if ;%L%; is already in what we've queued this run.
set "PADDED2=;!PREPEND!;"
set "TEST=!PADDED2:%NEEDLE%=!"
if not "!TEST!"=="!PADDED2!" goto :tryPrepend_done

rem Not present anywhere; queue it.
set "PREPEND=!PREPEND!;!L!"

:tryPrepend_done
goto :eof