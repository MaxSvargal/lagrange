## Why

On 2026-12-03 on 130 (dev2), `/srv/git/lagrange.git/forward.log` held 4.2 GB, grown since 2026-11-20, and the host disk stood at 97%, which stops lane starts at the disk floor. The mirror `post-receive` hook (`packages/lagrange_host/priv/ansible/roles/loop_host/templates/post-receive.j2:49-59` on `main` before this change, `deployment/FR-303`, `deployment/FR-455`, `deployment/FR-443`) appends the whole `git push --porcelain` output of every forward: the refspecs `+refs/heads/*` and `+refs/tags/*` name every head and tag, so each push writes one `=` line per ref the target already holds, thousands per push, and nothing ever rotates the file. A person reading the log needs only whether a forward went through and which refs moved or were refused.

## What Changes

- **One summary line per forward, and only the refs that moved or were refused (`deployment/FR-2021`).** The hook writes `TIME forward to URL pushed=N rejected=M exit=RC`, the `main held` line of `deployment/FR-443` when it applies, the porcelain line of each ref moved or refused, and the push's error output; `=` (up to date) lines, `To` and `Done` are dropped. The push's error output is kept apart from the porcelain lines so a `remote:` message cannot split a ref line.
- **The log stays bounded.** Before forwarding, a `forward.log` past 10 MB is cut to its newest 10 MB as `forward.log.1` (one old copy) and starts again empty. This cuts an existing oversized log, such as the 4.2 GB one, at the first push after the converge.
- The same template renders the hook of every mirror the role forwards from (the row's forward URL and each check host naming the row), so every mirror gets both.

## Non-Goals

- `forward.state` and the hook's mark (`deployment/FR-468`): unchanged.
- What is forwarded and when (`deployment/FR-303`, `deployment/FR-443`, `deployment/FR-455`, `deployment/FR-1529`): unchanged.
- A host-wide logrotate rule: the hook's own rotation needs no new package, unit or path list, and holds for a mirror the role adds later.
- A per-role disk quota (the `keep-each-host-role-under-a-disk-quota` draft).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-2021` (added); it narrows what `deployment/FR-303` writes to the log.

## Metric

- Size of `/srv/git/lagrange.git/forward.log` on 130: 4.2 GB on 2026-12-03. Target at most 10 MB, and at most 20 MB for the log and its one copy, per mirror.
- Lines per forward when no ref moved: about one per head and tag of the mirror today. Target 1.

## Impact

- `lagrange_host`: the `loop_host` role's `post-receive.j2` template and `packages/lagrange_host/test/loop_host_mirrors_test.exs`.
