## Context

`lagrange-rehearse REPO LANE CHANGE...` reads `~/.config/lagrange/rehearse-REPO.env` and starts one transient unit per run, named by the lane's short sha, with the working directory `$REHEARSE_CLONE` (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-rehearse:78`). Two runs of one repository share that clone and its `deps` and `_build`.

## Evidence

Read on 130 on 2026-11-29, as dev1, read only.

- `/home/dev1/loops/logs/rehearse-39d8b9b1.log` (mtime 10:07:57 +0300): `Waiting for lock on the deps directory`, then `Waiting for lock on the build directory`, then `** (Mix) no rehearsal recorded for hand-each-coder-task-its-context-pack: no change directory for hand-each-coder-task-its-context-pack`.
- `/home/dev1/loops/logs/rehearse-32fac654.log` (mtime 10:07:56 +0300): `Waiting for lock on the build directory`, then `** (Mix) no rehearsal recorded for let-agents-query-a-code-index, ...: no change directory for ...`.
- Mix's own deps and build locks serialised only the compile. The checkout and clean of the other unit had already changed the tree, so each rehearsal read the other lane's `openspec/changes`.

## Decisions

- **D1. An exclusive flock on a file in the clone's `.git` (FR-1912).** The lock lives with the clone, so every repository's clone has its own and no host path is added. `git clean` never touches `.git`. The unit opens fd 9 on `.git/lagrange-rehearse.lock` and tries `flock -n` first, so only a run that has to wait writes the waiting line, then blocks on `flock`.
- **D2. Hold it from before the fetch to after the push.** The fetch, checkout, clean, rehearsal, record commit and lane push all read or write the clone's tree and refs. The lock is released before the exit file is written.
- **D3. Children do not inherit the lock fd.** The work runs in a group with fd 9 closed, so a daemon a child leaves behind (an `epmd`, a git helper) cannot hold the lock after the unit ends. The unit's shell keeps its own copy until it releases it.
- **D4. No timeout and no second clone.** A waiting run waits as long as the run ahead of it; the caller's `--wait` already blocks on the exit file.

## Risks / Trade-offs

- [A stuck rehearsal blocks the next one of its repository] -> the stuck unit is visible as active in `systemctl --user`, and stopping it releases the lock. That is the same remedy as for a stuck run today.
