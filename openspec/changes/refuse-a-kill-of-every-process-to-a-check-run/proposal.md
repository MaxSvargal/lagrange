## Why

At 2026-11-29T23:41:42Z every process of the account `gate` on the check host 178 got SIGKILL in the same second: 40 units of its user manager (19 `lagrange-lane-gate-*` units, 19 `gatehouse-heavy-*` runs, `docker.service`, `dbus.service`) and most of its ssh sessions, while the user manager itself lived. Every lane, train and hotfix check on the host was lost at once. The shape is a `kill(-1, SIGKILL)` sent by a process of the account. procps-ng 4.0.4 `/usr/bin/kill` sends exactly that for any negative target given without `--`: `kill -9 -N`, `kill -s KILL -N` and `kill -TERM -N` all become `kill(-1, ...)` (traced on 130, design.md, Evidence). The platform already knew this for `-TERM -<pgid>` (`packages/gatehouse/lib/gatehouse/signal.ex:6`), but nothing stops a test or a gate script of one run from reaching every other run, and the source rule `ops/test/gates/group_kill_test.exs` misses two dynamic forms: a target that is text read from a file (`String.trim/1` of a pid file), and a `kill` behind `env`, `setsid`, `nice`, `timeout` or `stdbuf`. The lane gate's own stray sweep runs `env kill -s KILL "$vpid"` unchecked (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1263`). Nothing told the orchestrator either: the burst was found by hand. See design.md, Evidence.

## What Changes

- **A lane-gate run cannot signal every process of the account (`deployment/FR-1690`).** The run unit's command starts under `lagrange-killshield`, installed by the `loop_host` role beside `lagrange-lane-gate`. Its seccomp filter is inherited by every descendant and answers `kill(-1, SIG)` with EPERM; a kill of one pid or one process group passes. An entry whose shield fails its `--check` runs the command without it and prints one line saying so.
- **A heavy run's command cannot either (`testing/FR-1635`).** The heavy guard (`packages/gatehouse/priv/heavy_guard.pl`) installs the same filter in its child before the exec.
- **A burst is an alert (`deployment/FR-1691`, `deployment/FR-1692`).** `lagrange-lane-gate REPO killed` prints, from the user journal, each second of the last hour in which units of the account ended by SIGKILL, with their count. The loop host's units collector writes those lines for its check host into `killed-host.txt`, and the health pass finds `killall:178` when more than 10 units ended in one second.
- **The source rule sees the dynamic forms (`testing/FR-1634`).** `ops/test/gates/group_kill_test.exs` refuses a `kill` binary target built with `String.trim/1` (except `-0`), and scans a `kill` behind `env`, `setsid`, `nice`, `timeout` or `stdbuf` as the binary it is. The stray sweep proves its target positive; two tests and `mix lagrange.upgrade` parse a pid file into an integer above 1 before they signal it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: `deployment/FR-1690`, `deployment/FR-1691`, `deployment/FR-1692` (added).
- `testing`: `testing/FR-1634`, `testing/FR-1635` (added).

## Non-Goals

- A PID namespace per run (systemd `PrivatePIDs=`, or `unshare --pid` in `lagrange-as`): it breaks the heavy queue and the seat records, which store OS pids that other runs judge (design.md, D1). It needs a pid-namespace-safe identity for waiters and holders first: a later change.
- Naming the run that sent the kill of 2026-11-29: the logs that would name it on 178 (`~/loops/logs`, the heavy queue's `~/.local/state/gatehouse/queue-*`) were outside this lane's read access (design.md, Evidence).
- Signals to one wrong pid or one wrong group: the filter refuses only the account-wide kill.

## Metric

- Account-wide SIGKILL bursts on the check host that end more than one run: 1 on 2026-11-29 (40 units). Target 0: the filter refuses the call, and a burst that still happens opens `killall:178` within one health period.

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-killshield` (new), `files/lagrange-lane-gate` (the shield in front of the run, the `killed` verb, a proved stray target), `files/lagrange-health-units` (`killed-host.txt`), `tasks/checkouts.yml` (installs the shield).
- `packages/gatehouse/priv/heavy_guard.pl`: the filter in the child.
- `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex` and `health_pass/units.ex`: the `killall:178` finding and its limit `killall_units: 10`.
- `ops/test/gates/group_kill_test.exs`: the two dynamic forms; `packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex`, `packages/lagrange_host/test/loop_host_lane_gate_heavy_stop_test.exs` and `packages/gatehouse/test/mix/tasks/gatehouse_handback_test.exs`: a parsed pid above 1.
- New tests: `packages/lagrange_host/test/loop_host_kill_shield_test.exs`, `packages/gatehouse/test/gatehouse/heavy_guard_shield_test.exs`; a case in `packages/lagrange_loop/test/lagrange/loop/health_pass_test.exs`.
- The new no_new_privs bit stops a setuid program inside a run from gaining privileges: a run that calls `sudo` or `newuidmap` for real fails (design.md, Risks).
