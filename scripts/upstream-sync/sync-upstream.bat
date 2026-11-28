@echo off
setlocal
rem sync-upstream.bat - Check, back up, and merge an upstream DeepSeek Harness
rem branch into this working copy. The customization inventory this script
rem reports against lives in AGENTS.local.md at the repository root; keep the
rem two in step.
rem
rem Usage:
rem   sync-upstream.bat                                  read-only rehearsal
rem   sync-upstream.bat /check
rem   sync-upstream.bat /verify                          list the local delta
rem   sync-upstream.bat /merge                           snapshot, then merge
rem   sync-upstream.bat /merge /branch:master /remote:upstream
rem
rem Switches:
rem   /check     Fetch, then report whether the merge would conflict. Leaves the
rem              working tree, index, and HEAD untouched.
rem   /verify    Report uncommitted changes, commits this working copy has and
rem              upstream lacks, and upstream commits not merged yet.
rem   /merge     Write a bundle snapshot plus a backup branch, then merge.
rem   /branch:B  Upstream branch to sync. Defaults to master.
rem   /remote:R  Upstream remote. Defaults to 'upstream' when that remote is
rem              configured, otherwise 'origin'.
rem
rem Failure paths jump to labels at the bottom instead of running exit /b inside
rem nested parenthesis blocks: cmd loses the exit code when one block holds both
rem an exit /b and later command lines.
rem
rem Rehearsal uses `git merge-tree --write-tree`, which needs git 2.38 or newer.

chcp 65001 >nul
for %%I in ("%~dp0\..\..") do set "REPO_ROOT=%%~fI"
cd /d "%REPO_ROOT%"

set "MODE="
set "BRANCH="
set "REMOTE="

:parse_args
if "%~1"=="" goto args_done
set "ARG=%~1"
shift
set "KNOWN="
if /i "%ARG%"=="/check" (set "MODE=check" & set "KNOWN=1")
if /i "%ARG%"=="/verify" (set "MODE=verify" & set "KNOWN=1")
if /i "%ARG%"=="/merge" (set "MODE=merge" & set "KNOWN=1")
if /i "%ARG:~0,8%"=="/branch:" (set "BRANCH=%ARG:~8%" & set "KNOWN=1")
if /i "%ARG:~0,8%"=="/remote:" (set "REMOTE=%ARG:~8%" & set "KNOWN=1")
if not defined KNOWN goto fail_unknown_arg
goto parse_args
:args_done

if not defined MODE set "MODE=check"
if not defined BRANCH set "BRANCH=master"

git rev-parse --git-dir >nul 2>&1
if errorlevel 1 goto fail_not_repo

if defined REMOTE goto remote_ok
git remote get-url upstream >nul 2>&1
if errorlevel 1 goto use_origin
set "REMOTE=upstream"
goto remote_ok
:use_origin
set "REMOTE=origin"
:remote_ok

set "REMOTE_URL="
for /f "usebackq delims=" %%u in (`git remote get-url %REMOTE% 2^>nul`) do set "REMOTE_URL=%%u"
if not defined REMOTE_URL goto fail_remote_missing

set "UPSTREAM=%REMOTE%/%BRANCH%"

echo.
echo ==^> Sync plan
echo     repository : %REPO_ROOT%
echo     remote     : %REMOTE%  (%REMOTE_URL%)
echo     branch     : %UPSTREAM%
echo     mode       : %MODE%

echo.
rem A bare fetch updates the remote-tracking refs; `git fetch origin master`
rem would refresh only FETCH_HEAD and leave %UPSTREAM% stale.
echo ==^> Fetching %REMOTE%
git fetch %REMOTE%
if errorlevel 1 goto fail_fetch

git rev-parse --verify --quiet "%UPSTREAM%" >nul 2>&1
if errorlevel 1 goto fail_no_upstream_branch

if "%MODE%"=="verify" goto do_verify

set "REHEARSAL=%TEMP%\dsh-upstream-rehearsal.txt"
echo.
echo ==^> Rehearsing merge of %UPSTREAM% into HEAD
git merge-tree --write-tree --name-only %UPSTREAM% HEAD >"%REHEARSAL%" 2>&1
if errorlevel 1 (set "CONFLICTS=1") else (set "CONFLICTS=")

if defined CONFLICTS goto rehearsal_conflict
echo     OK: merge applies cleanly
if "%MODE%"=="check" goto done_ok
goto do_merge

:rehearsal_conflict
echo     WARN: merge reports conflicts in:
type "%REHEARSAL%"
if "%MODE%"=="check" goto done_ok
echo.
echo     WARN: resolve them in the merge step, then re-implement anything the
echo     WARN: inventory table in AGENTS.local.md lists.
goto fail_conflict

:do_verify
echo.
echo ==^> Uncommitted changes in this working copy
git status --short
echo.
echo ==^> Commits this working copy has and %UPSTREAM% lacks
git log --oneline %UPSTREAM%..HEAD
echo.
echo ==^> Files differing from %UPSTREAM%, committed or not
git diff -M --stat %UPSTREAM%
echo.
echo ==^> Upstream commits not merged yet
git log --oneline HEAD..%UPSTREAM%
echo.
echo Compare the result against the inventory table in AGENTS.local.md.
goto done_ok

:do_merge
set "DIRTY="
for /f "usebackq delims=" %%s in (`git status --porcelain`) do set "DIRTY=1"
if defined DIRTY (
  echo.
  echo     WARN: Working tree has uncommitted changes; the merge may refuse.
  echo     WARN: Commit or stash them first.
)

for /f "usebackq delims=" %%h in (`git rev-parse HEAD`) do set "BEFORE=%%h"

for /f "usebackq delims=" %%d in (`powershell -NoProfile -Command "Get-Date -Format yyyyMMdd-HHmm"`) do set "STAMP=%%d"
if not defined STAMP set "STAMP=manual"

echo.
echo ==^> Writing bundle snapshot ..\dsh-backup-%STAMP%.bundle
git bundle create "..\dsh-backup-%STAMP%.bundle" --all
if errorlevel 1 goto fail_bundle

echo.
echo ==^> Creating backup branch backup/pre-upstream-%STAMP%
git branch "backup/pre-upstream-%STAMP%"
if errorlevel 1 goto fail_backup_branch

echo.
echo ==^> Merging %UPSTREAM%
git merge %UPSTREAM%
if errorlevel 1 goto fail_merge

echo.
echo     OK: Merged %UPSTREAM% into the current branch

set "LOCKCHANGED="
for /f "usebackq delims=" %%f in (`git diff --name-only %BEFORE% HEAD -- pnpm-lock.yaml`) do set "LOCKCHANGED=1"
if defined LOCKCHANGED (
  echo.
  echo ==^> pnpm-lock.yaml changed; running pnpm install
  call pnpm install
  if errorlevel 1 goto fail_install
  echo     OK: Dependencies installed
)

echo.
echo Next: run this script with /verify and check the inventory table in
echo AGENTS.local.md, then run pnpm run build.
goto done_ok

:done_ok
endlocal
exit /b 0

:fail_unknown_arg
echo [FAIL] Unknown argument: %ARG%
exit /b 2

:fail_not_repo
echo [FAIL] Not inside a git repository.
exit /b 1

:fail_remote_missing
echo [FAIL] Remote %REMOTE% is not configured.
echo        Add it with: git remote add upstream https://github.com/deepseek-ai/deepseek-harness.git
exit /b 1

:fail_fetch
echo [FAIL] git fetch failed.
exit /b 1

:fail_no_upstream_branch
echo [FAIL] %UPSTREAM% does not exist after the fetch.
exit /b 1

:fail_conflict
echo [FAIL] Rehearsal found conflicts; nothing was merged.
echo        Backup and merge deliberately with: sync-upstream.bat /merge
exit /b 1

:fail_bundle
echo [FAIL] git bundle failed; no backup was written, so nothing was merged.
exit /b 1

:fail_backup_branch
echo [FAIL] git branch failed; the bundle exists but no backup branch was created.
exit /b 1

:fail_merge
echo [FAIL] Merge stopped on conflicts.
echo        Resolve the listed files, then run: git commit
echo        Discard with: git merge --abort
exit /b 1

:fail_install
echo [FAIL] pnpm install failed; the merge itself is committed.
exit /b 1
