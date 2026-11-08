## Why

The owner decided on 2026-11-08 that `mix prepush` leaves the push to `main`. A push to `main` waited on a recorded prepush pass of about 40 minutes, locally or imported from a loop host, before it could land. The proof is wanted, but after the landing and on the loop host, where it does not hold up the person.

## What Changes

- `.githooks/pre-push` runs `mix openspec.check` on every push, `main` included, and no longer reads `mix gatehouse.passed prepush`. `precommit` records no pass per commit, so there is no precommit record to add (`testing/FR-1112`).
- The loop_host role installs `/usr/local/bin/lagrange-green` and, on the mirror of the repository marked `prepush: true`, a `post-receive` hook. After each push of `main` the hook starts `lagrange-prepush main <sha>` as the prepush account in the background (`deployment/FR-257`).
- A pass moves `refs/heads/green` on the mirror to the sha, only forward: `green` is absent or an ancestor of the sha. A failure, a refused start, or a `green` that is not an ancestor writes `<sha><TAB><log path or reason>` to `lagrange-green-failed` in the mirror, which the loop status reads; the next pass clears it.
- The server loops' Lagrange checkouts follow `green`: the repository row's `branch` is `green`, the one place the role takes a loop's base branch from.
- `docs/agents/gates.md` states this.

## Non-Goals

- Changing `packages/gatehouse/priv/githooks/pre-push`, the hook Gatehouse ships to products.
- Reading the marker in the loop status: it names the file and its format.
- More than one prepush account per repository: the hook names one.

## Impact

- `.githooks/pre-push`, `docs/agents/gates.md`.
- `packages/lagrange_host`: `priv/ansible/roles/loop_host/files/lagrange-green`, `templates/post-receive.j2`, `tasks/prepush.yml`, `tasks/checkouts.yml`, `defaults/main.yml`, and the test `loop_host_prepush_test.exs`.
- `ops/test/pre_push_hook_test.exs`.
- Capabilities: `testing`, `deployment`.

## Consumers

- Every person who pushes `main`: the push now runs `openspec.check` only.
  Cost: a red `main` can land; the loop host finds it within one prepush and `green` stays behind.
  Escape hatch: `mix prepush` by hand before pushing.
- The server loops' Lagrange checkouts: follow `green`, which trails `main` by one proof.
  Cost: a landed change reaches the loops after its proof.
  Escape hatch: the row's `branch` set back to `main`.
- `packages/lagrange_host/priv/ansible/roles/loop_host`: one helper file per converge and one hook per prepush mirror.
  Cost: none; a repository row without `prepush: true` changes nothing.
