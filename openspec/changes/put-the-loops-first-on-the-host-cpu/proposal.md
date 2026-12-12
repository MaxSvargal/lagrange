## Why

Host 178 (64 cores) at load 190 on 2026-12-11 08:15: the lane-gate seats held about 19 cores, the pool lanes of dev1bel
and dev3bel about 25, the steward about 4. The loop unit `lagrange-loop-resher` started at 07:50 and spent more than
25 minutes in `mix compile` of its checkout. That compile ran in the `lagrange-mix` fallback slot
`/run/lagrange-mix/slot-14` at nice 19 in a `CPUWeight=idle` scope (`deployment/FR-1676`,
`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:189`), below the seats (nice 10) and the
lanes, so the loop starved: the watch's build took the first `mix` on `PATH`, that wrapper (see Evidence). The owner on 2026-12-11 (translated): loops first, remote lanes next, local last.

## Evidence

- `packages/lagrange_loop/lib/lagrange/loop/product_build.ex` on base `3e5c412258`: the watch's boot build
  (`coding-loop/FR-1962`) runs `System.cmd("mix", ["compile"])`, the first `mix` on the unit's `PATH`.
- `packages/lagrange_loop/lib/lagrange/loop/code_follow.ex` on the same base: the code follow (`coding-loop/FR-966`)
  compiles with the first `mix` on `PATH`.
- The unit `/home/gate/.config/systemd/user/lagrange-loop-resher.service` on 178: `PATH` holds
  `/home/gate/.local/bin`, the `lagrange-mix` link (`deployment/FR-1676`), before the toolchain's `bin`, as
  `coding-loop/FR-2228` keeps it for the commands the loop starts.
- `ps -eo pid,user,ni,cgroup` on 178, 2026-12-11: the loop units run in the gate account's `app.slice` (`CPUWeight=100`,
  `deployment/FR-294`), the seats in `lagrange.slice/lagrange-runs.slice` (default 100), the containers in the user
  manager's `user.slice` (`CPUWeight=2000`, `deployment/FR-1596`); the pool lanes run in `user-1001.slice` and
  `user-1003.slice`, which weigh 100 each, as the owner's `user-1000.slice` does.

## What Changes

- **The watch builds with its own mix (`coding-loop/FR-2358`, refining `coding-loop/FR-1962` and
  `coding-loop/FR-966`).** The boot build and the code follow's compile run the `mix` `setup` takes
  (`Lagrange.Loop.ServiceUnit.mix/1`, `coding-loop/FR-2228`), never the first `mix` on `PATH`, so they never wait for a
  seat or a fallback slot of `lagrange-mix`.
- **The loops first on the CPU (`deployment/FR-2630`, refining `deployment/FR-294`).** The loop_host role is the one
  source of the order. It writes the owner's `loop.slice` at `CPUWeight=5000` (`lagrange_loop_watch_cpu_weight`), above
  every other slice of the user manager, and a drop-in `10-loop-slice.conf` with `Slice=loop.slice` for each loop unit,
  restarting a running unit whose drop-in changed. It writes the system drop-in
  `user-<owner uid>.slice.d/10-lagrange-loop.conf` at `CPUWeight=1000` (`lagrange_loop_owner_cpu_weight`), so the
  owner's loops and seats outweigh a pool lane account's 100. Seats and runs keep 100, the filler 10.

## Non-Goals

- Caps on login sessions and a CPU quota for person accounts: `weigh-login-sessions-below-the-gate-units`
  (`deployment/FR-1941`).
- The loop's run units and the lane-gate seats share `lagrange-runs.slice`; splitting them is
  `run-checks-below-coders-on-the-loop-host` (`loop-host/FR-1551`).
- Converging a host: the orchestrator converges after landing.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-2358` (the watch builds with its own mix).
- `deployment`: adds `deployment/FR-2630` (the loops first on the CPU).

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/product_build.ex`, `code_follow.ex`, a test.
- The loop_host role's `tasks/slices.yml`, `tasks/repo.yml`, `defaults/main.yml`, two templates, their tests.
  Packages `lagrange_loop` and `lagrange_host`. No app, resource or new module.
