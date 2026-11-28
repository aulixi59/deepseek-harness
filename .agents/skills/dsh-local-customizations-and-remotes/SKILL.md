---
name: dsh-local-customizations-and-remotes
description: Register local customizations in AGENTS.local.md and push a deepseek-harness fork to several remotes. Use when adding customizations, setting up multi-remote pushurls, or syncing upstream.
---

# DSH Local Customizations and Remotes

This working copy tracks `github.com/deepseek-ai/deepseek-harness` and carries local changes registered in [AGENTS.local.md](../../../AGENTS.local.md). That registry and the remote layout are the only record of what this copy adds and where it publishes; keep both accurate.

## Register a local customization

1. Prefer a path upstream does not own — a new file or directory. Those never conflict on merge.
2. When the change must touch an upstream-owned file, append at a predictable position, such as the end of a section, so a later merge conflicts in one place.
3. Add one row to the table in `AGENTS.local.md`: the customization, its carrier files, whether upstream owns the carrier, and what to confirm after a merge.
4. After merging upstream, walk every row and confirm the described state still holds. The table is the list of what disappeared when something breaks.

## Keep the remote layout accurate

Resolve the current remotes before pushing or syncing.

```sh
git remote -v
git config --get-all remote.origin.pushurl
```

A common layout for this working copy:

| Remote | Role |
|---|---|
| `origin` | Own fork; default push target; `master` tracks it |
| `upstream` | Official repository; source for upstream sync only |
| `gitee` | Gitee mirror |

Whenever a remote is added, renamed, or dropped, update the remote table and the sync steps in `AGENTS.local.md` in the same change. Stale steps point at the wrong repository.

## Push to several remotes at once

Attach one pushurl per target to `origin`.

```sh
git remote set-url --add --push origin https://github.com/<owner>/deepseek-harness.git
git remote set-url --add --push origin https://gitee.com/<owner>/deepseek-harness.git
```

Once any `remote.<name>.pushurl` exists, git pushes only to the listed pushurls and ignores the fetch URL, so list every target, the fork included. A plain `git push` then reaches all of them.

Confirm the result per remote instead of trusting the exit code.

```sh
git ls-remote --heads origin master
git ls-remote --heads gitee master
```

Multiple pushurls are attempted in order. A failure on one prints an error and returns a nonzero exit while the others still receive the push. Re-run `git push`; an already-updated remote reports `Everything up-to-date`. Compare each remote head against `git rev-parse HEAD`.

Do not pass `-u` when pushing to a mirror remote: `git push -u gitee master` repoints `master`'s tracking branch to `gitee/master`. Restore it with `git branch --set-upstream-to=origin/master master`.

HTTPS pushes to GitHub from this machine intermittently fail with `Connection was reset` or a 443 connect timeout while TCP probes succeed. Retry before treating it as a configuration error.

## Sync upstream

Sync against `upstream/master`, never `origin/master`: `origin` is the fork and lacks the official commits. The rehearsable sequence lives in [AGENTS.local.md](../../../AGENTS.local.md) and is scripted in [sync-upstream.bat](../../../scripts/upstream-sync/sync-upstream.bat), which selects `upstream` automatically when it exists. Back up with both a bundle and a branch before merging, then re-check the customization table.
