## Why

The mirror's `post-receive` hook runs as whoever pushed, for example `dev1`, and called `lagrange-as -n dev2 lagrange-green`. `lagrange-as` refuses to become another account unless run as root, and the hook sent its output to `/dev/null`. On the server no push of `main` was proven and nothing recorded why.

## What Changes

- The hook only writes the pushed `main` sha to `lagrange-green-request` in the mirror (temporary file, then move, group-writable). If that write fails it writes `<sha><TAB>request not written: <reason>` to `lagrange-green-failed`. It starts nothing and needs no privilege.
- The role installs, as the prepush account, a `systemd --user` path unit `lagrange-green.path` (`PathChanged` on the request) and a oneshot `lagrange-green.service` that runs `lagrange-green <mirror> <sha> <lagrange-prepush>`. The path unit is enabled by its `paths.target.wants` link, and the user manager is told only when a unit file or the link changed.
- `lagrange-green` is unchanged: its lock and its proof of the mirror's current `main` tip collapse a burst of pushes to one proof.

## Non-Goals

- A sudoers rule or any new privilege.
- Changing what a proof does (`deployment/FR-258/S2` to `S4`).

## Impact

- `packages/lagrange_host`: `priv/ansible/roles/loop_host/templates/post-receive.j2`, new `templates/lagrange-green.path.j2` and `lagrange-green.service.j2`, `tasks/prepush.yml`, and `test/loop_host_prepush_test.exs`.
- Capability: `deployment`.

## Consumers

- Every person who pushes `main` to the prepush mirror: the hook is quieter and cannot fail the push.
  Cost: none.
  Escape hatch: run `lagrange-green` by hand as the prepush account.
- The prepush account: gains two user units under lingering.
  Cost: a request file change starts one proof; a push during a proof starts the next after it.
  Escape hatch: `systemctl --user disable --now lagrange-green.path`.
