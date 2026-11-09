## Why

A converge fast-forwards a loop checkout and reruns `mix lagrange.loop
setup` when the lock file or host profile changed, but the role starts
the unit only when it is not already enabled and active. A running loop
keeps its old BEAM, code and profile. On 2026-11-09 the profile gained a
pool account and the unit file changed (`NeedDaemonReload=yes`), while
the loop still ran its 2026-11-08 boot.

## What Changes

- With `watch`, when the setup ran and succeeded, or the checkout
  fast-forwarded in this converge, and the unit is active, the role runs
  `systemctl --user daemon-reload` and `restart` of the unit as the
  account.
- A stopped unit keeps the `enable --now` path. A failed restart is a
  `warning:`, not a failure, like the setup.

## Non-Goals

- Draining a turn before the restart.
- Restarting a unit when nothing moved.

## Impact

- `packages/lagrange_host`: `priv/ansible/roles/loop_host/tasks/repo.yml`
  and `test/loop_host_unit_restart_test.exs`.
- Capability: `deployment`.

## Consumers

- The person running a loop on a host: a converge that moves the code
  now moves the running loop too.
  Cost: a turn in progress ends with the restart, and the next watch
  tick marks its loop `orphaned` and dispatches the change again.
  Escape hatch: run the converge while no loop is live, or
  `systemctl --user stop` the unit first.
