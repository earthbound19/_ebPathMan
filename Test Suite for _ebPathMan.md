# _ebPathMan — Tests

Regression and behavior tests for `install_eb_env.cmd` and `_eb_env.cmd`.
Run the "minimal regression pass" at the end after any change to either
script. Run the full list before tagging a release.

Setup conventions:
- "Fresh cmd" means a new `cmd.exe` process launched from `Win+R` > `cmd`,
  not a tab in an existing terminal and not a subshell of an already-prepped
  cmd. Terminal hosts that customize their environment (Windows Terminal
  profiles, IDE integrated shells) can mask or change the result, so they're
  excluded unless a test explicitly says otherwise.
- `%USERPROFILE%\.cmdrc\` is the default install directory; tests that use a
  custom install dir say so.
- Tests marked "known limitation" describe accepted behavior, not bugs. They
  are listed so a future reader doesn't mistake them for regressions.
- Tests are grouped by stage: installer, AutoRun behavior, `_eb_env.cmd` behavior, dedupe/idempotency, bypass/uninstall, cross-shell, and edge cases. Run them after any change to `install_eb_env.cmd` or `_eb_env.cmd`.

Here's a full test list, organized by what it verifies. Each entry is setup > action > expected. Anything that's a known limitation is marked as such so you don't mistake it for a regression.

## A. Installer — `install_eb_env.cmd`

**A1. Installer runs to completion from the repo root.**

- Setup: fresh clone, `absolute_paths.txt` and `relative_paths.txt` present (may be empty or contain only comments).
- Action: `cd` to repo root, run `install_eb_env.cmd`.
- Expected: prints `Installing to:`, `Wrote: "...\_eb_env.cmd"`, a `Wrote: "...\extra_paths.txt" (...)` line, `Registered AutoRun: ...`, and the closing "Open a NEW cmd window" message. Exit code 0.

**A2. Installer errors clearly if `_eb_env.cmd` is missing.**

- Setup: temporarily rename `_eb_env.cmd` in the repo.
- Action: run `install_eb_env.cmd`.
- Expected: prints an `ERROR:` message naming the missing file and exits without creating the install dir or touching the registry. Restore the file afterward.

**A3. Installer creates the install directory if absent.**

- Setup: `rmdir /s /q "%USERPROFILE%\.cmdrc"` (or rename it aside).
- Action: run `install_eb_env.cmd`.
- Expected: directory is created, files are placed in it, AutoRun is registered.

**A4. Installer writes `_eb_env.cmd` byte-for-byte from the repo.**

- Action: `fc /b "_eb_env.cmd" "%USERPROFILE%\.cmdrc\_eb_env.cmd"`.
- Expected: no differences reported.

**A5. Installer merges the current directory.**

- Setup: empty `extra_paths.txt` (delete it first).
- Action: `cd` to some directory, run `install_eb_env.cmd` from there (with `_eb_env.cmd` available via the installer's own path).
- Expected: that directory appears verbatim in `extra_paths.txt`.

**A6. Installer merges `absolute_paths.txt` entries.**

- Setup: `absolute_paths.txt` contains one valid absolute path.
- Action: run installer.
- Expected: that path appears verbatim in `extra_paths.txt`.

**A7. Installer resolves `relative_paths.txt` against the current directory.**

- Setup: `relative_paths.txt` contains `foo\bar` where `<cwd>\foo\bar` exists.
- Action: run installer from that directory.
- Expected: `extra_paths.txt` contains `<cwd>\foo\bar` (absolute).

**A8. Installer skips entries that do not exist.**

- Setup: `absolute_paths.txt` contains `C:\this\does\not\exist\anywhere`.
- Action: run installer.
- Expected: no such line appears in `extra_paths.txt`. No error printed for it.

**A9. Installer skips comments and blank lines.**

- Setup: `absolute_paths.txt` contains a `# comment`, a blank line, and one valid path.
- Action: run installer.
- Expected: only the valid path appears in `extra_paths.txt`. The comment and blank are not written.

**A10. Installer strips surrounding quotes.**

- Setup: `absolute_paths.txt` contains `"C:\path with spaces\dir"` (quoted, existing).
- Action: run installer.
- Expected: `extra_paths.txt` contains `C:\path with spaces\dir` unquoted.

**A11. Installer reports "0 new entries" on a second run.**

- Action: run installer twice from the same directory.
- Expected: second run prints `(0 new entries; existing file unchanged)`.

**A12. Installer appends from a different directory.**

- Setup: `cd` to a second directory containing its own `absolute_paths.txt`.
- Action: run installer there.
- Expected: paths from that directory are appended to `extra_paths.txt`. Previously-added entries remain.

**A13. Installer overwrites `_eb_env.cmd` on every run.**

- Setup: modify `_eb_env.cmd` in the repo (add a harmless comment), run installer, then modify the installed copy.
- Action: re-run installer from the repo.
- Expected: installed copy matches the repo copy again.

**A14. Installer accepts a custom install directory.**

- Action: `install_eb_env.cmd D:\some\other\dir`.
- Expected: `_eb_env.cmd` and `extra_paths.txt` are created there instead of `%USERPROFILE%\.cmdrc`. Registry value points at that directory.

**A15. Registry value type is correct.**

- Action: `reg query "HKCU\Software\Microsoft\Command Processor" /v AutoRun`.
- Expected: type is `REG_EXPAND_SZ`, data is `"%USERPROFILE%\.cmdrc\_eb_env.cmd"` (quoted, with the env var reference intact).

**A16. Re-running is safe and does not duplicate entries.**

- Action: run installer twice from the same directory; `type "%USERPROFILE%\.cmdrc\extra_paths.txt"`.
- Expected: no duplicates.

## B. AutoRun behavior in a fresh cmd

**B1. Fresh cmd has the hook fire.**

- Setup: open cmd via `Win+R` > `cmd` (not from an existing prepped cmd, not from a terminal that sanitizes its environment).
- Action: `echo %_ENV_EB_CMD_LOADED%`.
- Expected: `1`.

**B2. Fresh cmd has prepended paths.**

- Action: `echo %PATH%`.
- Expected: PATH begins with the entries from `extra_paths.txt` (most recently queued first is fine; order follows the file, minus rejects).

**B3. Prepend means our dirs win.**

- Setup: `extra_paths.txt` contains a directory with a `sort.exe`.
- Action: fresh cmd, `where sort` (or just run the command and see which binary executes).
- Expected: the one in your directory is found first.

**B4. Missing `extra_paths.txt` is a silent no-op.**

- Setup: rename `%USERPROFILE%\.cmdrc\extra_paths.txt` aside.
- Action: fresh cmd, `echo %PATH%`, `echo %_ENV_EB_CMD_LOADED%`.
- Expected: PATH is unchanged from a system default. `_ENV_EB_CMD_LOADED` is `1` (AutoRun ran; the script just bailed). No error output. Restore the file.

**B5. `cmd /d` from `Win+R` bypasses AutoRun.**

- Action: `Win+R` > `cmd /d`, then `echo %_ENV_EB_CMD_LOADED%` and `echo %PATH%`.
- Expected: `_ENV_EB_CMD_LOADED` is empty; PATH has no prepends. (This is the only valid `/d` test — see D4.)

## C. `_eb_env.cmd` invoked manually

**C1. Manual invocation in a clean environment adds paths.**

- Setup: `Win+R` > `cmd /d` so AutoRun is bypassed, then `set "_ENV_EB_CMD_LOADED="` as a belt-and-braces measure.
- Action: `call "%USERPROFILE%\.cmdrc\_eb_env.cmd"`, then `echo %PATH%`.
- Expected: prepends appear.

**C2. Manual invocation propagates PATH out of `setlocal`.**

- Same setup as C1, same actions, but check PATH **after** the call (not inside any subsequent block).
- Expected: prepends are present in the interactive session — that's the whole point of the `endlocal & set` line, and it's the bug we hit when that line was inside a parenthesized block.

**C3. Second manual call in the same session is a no-op via the guard.**

- Setup: fresh cmd (AutoRun fired).
- Action: `call "%USERPROFILE%\.cmdrc\_eb_env.cmd"` and check PATH before/after.
- Expected: identical, and the call returns immediately. The guard `_ENV_EB_CMD_LOADED` short-circuits.

**C4. Second manual call with guard cleared does not duplicate.**

- Setup: fresh cmd, then `set "_ENV_EB_CMD_LOADED="`.
- Action: `call "%USERPROFILE%\.cmdrc\_eb_env.cmd"`, compare PATH before/after.
- Expected: identical. This exercises the dedupe subroutine, not just the guard.

**C5. Dedupe against an existing PATH entry.**

- Setup: fresh cmd (`cmd /d` from `Win+R`), then `set "PATH=C:\Users\...\_ebPathMan;%PATH%"`, then clear the guard.
- Action: call `_eb_env.cmd`.
- Expected: the entry appears exactly once, not twice.

## D. Dedupe, idempotency, inheritance

**D1. Installer re-run idempotency.** See A11 and A16.
**D2. Script re-run idempotency within a process.** See C4.
**D3. Script no-ops when its paths are already in PATH.** See C5.
**D4. `cmd /d` from an already-prepped cmd inherits PATH.**

- Setup: fresh prepped cmd.
- Action: `cmd /d`, then `echo %PATH%` and `echo %_ENV_EB_CMD_LOADED%`.
- Expected: PATH is inherited (prepends still present), `_ENV_EB_CMD_LOADED` is inherited as `1`. **This is correct behavior, not a bug.** `/d` only suppresses AutoRun; it does not scrub inherited environment variables. The only meaningful `/d` test is B5.

**D5. Paths are only prepended once even after multiple merges.**

- Setup: install from two directories whose `absolute_paths.txt` share an entry.
- Action: inspect `extra_paths.txt`.
- Expected: the shared entry appears once.

## E. Bypass and uninstall

**E1. Uninstall removes AutoRun.**

- Action: `reg delete "HKCU\Software\Microsoft\Command Processor" /v AutoRun /f`.
- Then: fresh cmd, `echo %_ENV_EB_CMD_LOADED%`.
- Expected: empty. PATH is untouched by the hook (prepends absent).

**E2. Files persist after uninstall.**

- After E1, `dir "%USERPROFILE%\.cmdrc\"`.
- Expected: `_eb_env.cmd` and `extra_paths.txt` still present. (Uninstall removes the hook, not the data.)

**E3. Reinstall after uninstall works.**

- Action: re-run the installer, open a fresh cmd.
- Expected: `_ENV_EB_CMD_LOADED=1`, prepends present.

## F. Cross-shell / cross-terminal

**F1. MSYS2 bash inherits prepended PATH.**

- Setup: fresh cmd (AutoRun fired).
- Action: launch MSYS2 bash from that cmd, then `echo $PATH`.
- Expected: prepended dirs are visible (in MSYS path syntax, `C:\foo` appears as `/c/foo`).

**F2. `cmd /d` launched from MSYS2 bash uses inherited environment.**

- Setup: MSYS2 bash whose parent cmd was prepped.
- Action: `cmd /d`, `echo %_ENV_EB_CMD_LOADED%`.
- Expected: `1` (inherited). Same note as D4: this is inheritance, not AutoRun.

**F3. Windows Terminal with a custom profile.**

- If a WT profile sets PATH explicitly, it may clobber the prepends. Verify `echo %PATH%` in a WT cmd tab matches what you get from `Win+R` > `cmd`. If it doesn't, WT's profile is the culprit — nothing in this toolset can prevent that.

## G. Edge cases and known limitations

These are documented as _known behavior_, not regressions. Each is worth confirming once after major changes, and then leaving alone.

**G1. Paths with spaces.**

- Action: add `C:\Program Files\something` to `absolute_paths.txt`, reinstall, check PATH.
- Expected: works end to end. No quotes needed in the list file.

**G2. Trailing backslash normalization.**

- Action: put `C:\Tools\bin\` in `absolute_paths.txt`, reinstall.
- Expected: stored as `C:\Tools\bin` (one trailing `\` stripped). A root like `C:\` is preserved.

**G3. Relative entries with `..` are not normalized.**

- Action: `relative_paths.txt` contains `..\sibling`.
- Expected: stored as `<cwd>\..\sibling` in `extra_paths.txt`. It will work for PATH purposes but will not dedupe against a later normalized `C:\real\sibling`. Known limitation.

**G4. Paths containing `!` may break.**

- Action: put a path with `!` in `absolute_paths.txt` (e.g. `C:\weird!dir`), reinstall, open a fresh cmd.
- Expected: the entry may be dropped or mangled, because `_eb_env.cmd` runs with `EnableDelayedExpansion` on. Known limitation. Documented, not fixed.

**G5. Paths containing `&`, `|`, `<`, `>`, `^` may break in the installer.**

- Action: put a path containing `&` in `absolute_paths.txt`, reinstall.
- Expected: the installer's append line may mangle it. Known limitation. Documented, not fixed.

**G6. Installer run as Administrator.**

- Setup: open an elevated cmd, run `install_eb_env.cmd`.
- Current expected: it "succeeds" but installs into the _admin account's_ `%USERPROFILE%` and hive, so your normal user's cmd is unaffected. This is silently wrong. If you add the admin-detection guard, this test changes to "installer exits with an error."

**G7. Empty `absolute_paths.txt` / `relative_paths.txt` / both.**

- Action: install with both files empty.
- Expected: only the current directory is added. No errors. Informational "Note: no …" lines only if a file is _absent_, not if it's empty.

**G8. `extra_paths.txt` contains only comments and blanks.**

- Action: open a fresh cmd.
- Expected: `_ENV_EB_CMD_LOADED=1`, PATH unchanged. No errors.

**G9. `extra_paths.txt` contains a duplicate line.**

- Action: manually add a duplicate of an existing entry.
- Expected: the script's `PREPEND`/`PADDED2` test catches it, so it's prepended only once.

**G10. Installer merges with `%CD%` (not `%~dp0`).**

- Setup: place a copy of `install_eb_env.cmd` and `_eb_env.cmd` in a directory A; place `absolute_paths.txt` in a directory B.
- Action: from directory B, invoke `A\install_eb_env.cmd`.
- Expected: the installer reads `absolute_paths.txt` from B (the CWD), not from A. This is the design choice that makes per-repo merges work; test it if you ever refactor path handling.

## How to run this quickly

For a minimal regression pass after any change, run in order: **A1, A5–A8, A11, A16, B1, B2, B5, C1, C4, C5, E1, E3**. That covers the load-bearing behavior without the long tail. Run the full list before tagging a release.