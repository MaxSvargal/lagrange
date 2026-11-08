## Context

`pre-push` read `_build/prepush.passed` through `mix gatehouse.passed` (`testing/FR-940`), so a push to `main` needed a full local run or an import of one (`testing/FR-1111`). `lagrange-prepush` (`deployment/FR-256`) already runs the gate on the loop host in the account's own clone and records `prepush-<shortsha>.exit`.

## Decisions

### D1. The hook runs the process check, and precommit for main

The owner's rule is that a push to `main` needs the lanes' precommit pass. `mix gatehouse.passed precommit` has nothing to read (`Gatehouse.Gates.record_commit/3` runs for `prepush` only), so the hook runs `mix precommit` itself after `mix openspec.check`, for a push that updates `main` or `master` to a commit. `testing/FR-1113` makes it return at once on a tree that already passed. A deletion of `main` and every other branch run the check only. The shipped hook under `packages/gatehouse/priv/githooks` is not this task's and keeps its rule.

### D2. The mirror starts the proof, as the account

`post-receive` runs as whoever pushed. It reads the pushed refs, skips all but `refs/heads/main` and a deletion, and starts `lagrange-as -n <account> lagrange-green <mirror> <sha> <lagrange-prepush>` with `nohup` in the background, so the push returns at once. The account is the one whose row works in the repository marked `prepush: true`; one account per repository.

### D3. `lagrange-green` moves green forward only

It calls `lagrange-prepush main <sha>` then `lagrange-prepush --wait <short>`. On exit 0 it reads `refs/heads/green`; absent, or an ancestor of the sha, it runs `git update-ref refs/heads/green <sha> <old>`, which also refuses a green that moved meanwhile. Any other case leaves green and writes the marker. A pass removes the marker.

### D4. The marker is one file with one row

`lagrange-green-failed` in the bare mirror holds `<sha><TAB><log path or reason>`, written to a temporary file and moved. A failed prepush gives the log path from `--wait`'s first line; a refused start (another run is active) or a non-ancestor green gives the reason.

### D5. The loops follow green through the row

The loop checkouts clone and fast-forward the row's `branch` (`tasks/repo.yml`). Setting the Lagrange row's `branch` to `green` makes them follow it; the role needs no new key. The first push of `main` creates `green`, so the first converge after it clones.

### D6. Status reads the marker through the checkout's origin

A loop's checkout is cloned from the mirror, so `git remote get-url origin` names it. `Lagrange.Loop.Status` reads `lagrange-green-failed` there when origin is an existing directory, and shows `Red main: <sha> <log path or reason>` before the runs; `status --json` carries it as `red_main`. No marker, or an origin that is not a local directory, shows nothing.

## Enforcement

- `testing/FR-1112/S1` to `S3`: `ops/test/pre_push_hook_test.exs`, the real hook in a scratch repository with a stub `mix`.
- `coding-loop/FR-238/S1`, `S2`: `packages/lagrange_loop/test/lagrange/loop/status_test.exs`, over a scratch checkout whose origin is a directory.
- `deployment/FR-258/S1` to `S4`: `packages/lagrange_host/test/loop_host_prepush_test.exs`, the real role, hook and scripts over a real bare mirror and pushes, with stub `systemd-run`, `systemctl`, `lagrange-as` and `mix`.
