## Context

`pre-push` read `_build/prepush.passed` through `mix gatehouse.passed` (`testing/FR-940`), so a push to `main` needed a full local run or an import of one (`testing/FR-1111`). `lagrange-prepush` (`deployment/FR-256`) already runs the gate on the loop host in the account's own clone and records `prepush-<shortsha>.exit`.

## Decisions

### D1. The hook asks for nothing but the process check

`mix gatehouse.passed precommit` has nothing to read: `Gatehouse.Gates.record_commit/3` runs for `prepush` only. The hook runs `mix openspec.check` for every pushed ref. The shipped hook under `packages/gatehouse/priv/githooks` is not this task's and keeps its rule.

### D2. The mirror starts the proof, as the account

`post-receive` runs as whoever pushed. It reads the pushed refs, skips all but `refs/heads/main` and a deletion, and starts `lagrange-as -n <account> lagrange-green <mirror> <sha> <lagrange-prepush>` with `nohup` in the background, so the push returns at once. The account is the one whose row works in the repository marked `prepush: true`; one account per repository.

### D3. `lagrange-green` moves green forward only

It calls `lagrange-prepush main <sha>` then `lagrange-prepush --wait <short>`. On exit 0 it reads `refs/heads/green`; absent, or an ancestor of the sha, it runs `git update-ref refs/heads/green <sha> <old>`, which also refuses a green that moved meanwhile. Any other case leaves green and writes the marker. A pass removes the marker.

### D4. The marker is one file with one row

`lagrange-green-failed` in the bare mirror holds `<sha><TAB><log path or reason>`, written to a temporary file and moved. A failed prepush gives the log path from `--wait`'s first line; a refused start (another run is active) or a non-ancestor green gives the reason.

### D5. The loops follow green through the row

The loop checkouts clone and fast-forward the row's `branch` (`tasks/repo.yml`). Setting the Lagrange row's `branch` to `green` makes them follow it; the role needs no new key. The first push of `main` creates `green`, so the first converge after it clones.

## Enforcement

- `testing/FR-1112/S1`, `S2`: `ops/test/pre_push_hook_test.exs`, the real hook in a scratch repository with a stub `mix`.
- `deployment/FR-257/S1` to `S4`: `packages/lagrange_host/test/loop_host_prepush_test.exs`, the real role, hook and scripts over a real bare mirror and pushes, with stub `systemd-run`, `systemctl`, `lagrange-as` and `mix`.
