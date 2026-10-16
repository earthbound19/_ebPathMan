# _ebPathMan

## DESCRIPTION
Toolset to simplify PATH modification per-user on Windows. The per-user `cmd.exe` AutoRun hook prepends the directories listed in `extra_paths.txt` to `PATH` in every new cmd session. It's permanent but easily modifiable. The effect is per CMD session. It does not touch the System PATH, does not require administrative privileges, and does not have the System PATH length limit.

## DEPENDENCIES

Windows cmd.exe. People call it many things — "terminal," "command box," "command prompt," and sometimes "DOS box."

## INSTALLATION AND USAGE
Clone this repo:

    git clone https://github.com/earthbound19/_ebPathMan

Open a cmd prompt as a regular user to a directory you want added to your PATH (for that user). That directory may optionally contain either or both of these files, which list directories to also add, one per line:

- `absolute_paths.txt` — one absolute Windows path per line. Lines beginning with `#` are comments and are ignored. Blank lines are ignored. Surrounding quote marks are optional.
- `relative_paths.txt` — one path per line, the paths relative to the directory the installer is run from. The installer resolves each entry against that directory before adding it (it adapts them to absolute paths). Same comment and blank-line rules.

Run the installer from that directory, again with regular user permissions, not as admin:
    install__eb_env.cmd

Files installed to `%USERPROFILE%\.cmdrc\` by the installer script:

- `_eb_env.cmd` — the AutoRun bootstrap. Reads `extra_paths.txt` at every cmd launch, filters to directories that actually exist, dedupes against the current `PATH` and against itself, and prepends the survivors so they take precedence over system paths. Precedence over system paths means for example that if one of the directories you have added by this setup to `%PATH%` has a `sort.exe`, that `sort.exe` will be used in any commands instead of the radioactive crap cakes-eating bunny-hater Windows `sort.exe` executable.

This dynamic path pre-loading is silent, fast, no side effects beyond `PATH` in the current process.
- `extra_paths.txt` — the single source of truth for auto-preloaded paths. One absolute path per line, `#` comments allowed.

Installer:

- `install__eb_env.cmd` — run once from any directory you want added to PATH, without administrative privileges. It:
  1. Creates `%USERPROFILE%\.cmdrc\` if needed.
  2. Writes `_eb_env.cmd` there.
  3. Takes the directory you run it from, and every entry of `absolute_paths.txt` and `relative_paths.txt` in that directory (the latter resolved as absolute paths against that directory), and merges them into `extra_paths.txt`. It only adds paths which are not already present in that list. Paths which are found to not exist in the system are not added. Entries are never removed by the installer.
  4. Sets `HKCU\Software\Microsoft\Command Processor\AutoRun` to the quoted path of the installed `_eb_env.cmd`, as a `REG_EXPAND_SZ` value. This is what makes that command (which adds these paths) run just after CMD load (and before you're able to use it).

Re-running the installer from any other directory that has `absolute_paths.txt` and/or `relative_paths.txt` files is safe and recommended. This will add paths from any other repositories or other setups you desire. The merge step is idempotent, and the registry value is overwritten with the same value. If neither list file is present in the directory you run the installer from, only that directory itself is added — which is a valid way to add a single directory to your auto-preloaded PATH.

To change the set of auto-preloaded paths after installation, edit `%USERPROFILE%\.cmdrc\extra_paths.txt` directly, or edit `absolute_paths.txt` / `relative_paths.txt` in this or any repo or project, and re-run `install__eb_env.cmd`. To *remove* a path, delete its line from `%USERPROFILE%\.cmdrc\extra_paths.txt`; the installer never removes entries.

After installation, open a new cmd window. Verify path content was modified by AutoRun, with these commands:

    echo %PATH%
    echo %_ENV_EB_CMD_LOADED%

Also verify the created registry entry with:

    reg query "HKCU\Software\Microsoft\Command Processor" /v AutoRun

To see the contents of extra_paths.txt (expected paths dynamically added to PATH on CMD load) at any time, from a CMD prompt, run:

    type "%USERPROFILE%\.cmdrc\extra_paths.txt"

And see the installed directory contents with:

	dir "%USERPROFILE%\.cmdrc\

A note about `%_ENV_EB_CMD_LOADED%` : it's set by `_eb_env.cmd` to `1` on first load and used as a recursion guard. If it's empty, AutoRun didn't run.

To bypass AutoRun in a load of CMD, load CMD with `cmd /d`. To remove the AutoRun (pre-loading of paths), run:

    reg delete "HKCU\Software\Microsoft\Command Processor" /v AutoRun /f

## TESTING

See `Test Suite for _ebPathMan.md`

## Known limitations worth documenting, not fixing

These are papercuts, not bugs, but mentioned to hopefully avoid discovering them the hard way:

- **Paths containing `!` will break.** `_eb_env.cmd` runs with `EnableDelayedExpansion` on, so a `!` in a path is eaten by the parser. Unusual on Windows, but possible.
- **Paths containing `&`, `|`, `<`, `>`, `^` may misbehave in the installer's append.** The line `>> "%MERGED%" echo %CAND%` doesn't quote `%CAND%` in a way that protects those characters. Also unusual, also worth a one-liner in the README.
- **`..` segments in `relative_paths.txt` are not normalized.** `..\foo` becomes `C:\repo\..\foo` in `extra_paths.txt` and won't dedupe against a future `C:\foo`.
- **The installer never removes entries.**

#### Options which are not implemented

A context-menu entry ("Open dev cmd here") could be created per-user, without admin rights, by registering a shell verb under `HKCU\Software\Classes\Directory\shell` and `HKCU\Software\Classes\Directory\Background\shell` that invokes a small wrapper. The wrapper would source the installed `_eb_env.cmd` (or any other scripted command), loading files instead in the context-menu-clicked directory, and optionally source a per-directory path list if one is present, and start `cmd /k`.

A per-directory path list (for repo-specific tooling) could be loaded on demand from an interactive prompt by a small companion script that performs the same prepend-and-dedupe logic as `_eb_env.cmd`, against an arbitrary list file passed as its argument.

##### Vestigial tools

Previously used tools that can modify paths are in the `/util` folder:

    PathEditor.exe
    modpath.exe
    modpath32.exe

These are utilities that can permanently modify PATH; to add entries that always load no matter what; you might call them static, and harder to modify.