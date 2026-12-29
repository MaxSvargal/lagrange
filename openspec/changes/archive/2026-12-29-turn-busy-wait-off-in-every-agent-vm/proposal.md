## Why

Only the VMs a gate or the loop starts run with scheduler busy-wait off.
`testing/FR-1284` (`bound-the-schedulers-of-gate-and-test-vms`, on `main`)
gives every child VM of a gate `+S N:N` and `+sbwt none +sbwtdcpu none
+sbwtdio none` through `Gatehouse.Budget.child_env/3`
(`packages/gatehouse/lib/gatehouse/budget.ex:147`), and `coding-loop/FR-419`
gives the same to a loop's gate checks and coder turns. A VM an agent starts
from its own shell gets neither: the top-level `mix precommit`, `mix
gatehouse.run precommit` and `mix test` of every interactive or lane session.

MEASURED 2026-11-17 by the orchestrator on the 14-CPU Mac at load 71: 20 of
24 running `beam.smp` had no busy-wait flag, all of them started from agent
shells. On the loop host the same flags with `+S 2:2` cut one suite's CPU
from 61-62 s to 43.7 s and its involuntary context switches from 3.3 M to
151 k (`docs/measurements/2026.md`, "One package suite with and without the
flags"). Each idle scheduler that spins takes CPU the other seats need.

Nothing shows the gap either: the count above took a hand-written `ps`
query.

## What Changes

- The `gatehouse-openspec` plugin's `SessionStart` hook writes one line to
  `CLAUDE_ENV_FILE` that adds the three busy-wait flags to `ERL_AFLAGS` in
  every Bash command of the session, keeping any value already there and
  any `+sbwt` the operator chose (`testing/FR-1351`). It adds no `+S`: a VM
  alone keeps every core, and a gate still adds the seat share to its
  children by `testing/FR-1284`.
- `mix gatehouse.heavy status` ends with a line counting the machine's
  running VMs and those still busy-waiting (`testing/FR-1352`).
- The loop host needs nothing new here: the approved
  `set-the-vm-scheduler-flags-through-the-host-role` (`deployment/FR-397`)
  already writes the flags into the prepush, lane-gate and loop units on
  dev1. This change measures both seats after both land, which replaces
  task 2.2 of `bound-the-schedulers-of-gate-and-test-vms`.

## Non-Goals

- A scheduler bound (`+S`) on a VM an agent starts. One VM alone on a seat
  should keep its cores; the share stays `testing/FR-1284`'s, for children.
- Any change to `testing/FR-908`, `testing/FR-1284`, `coding-loop/FR-419` or
  `deployment/FR-397`. They are reused as written.
- A new setting to turn the hook off. An operator who wants busy-wait on
  sets their own `+sbwt` in `ERL_AFLAGS`, which the hook keeps.
- Killing or restarting VMs that already run.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1351` (an agent session's VMs run with
  busy-wait off) and `testing/FR-1352` (the heavy-run status counts VMs left
  busy-waiting).

## Metric

- Share of running `beam.smp` without busy-wait off on the Mac at a load of
  50 or more: 20 of 24 MEASURED 2026-11-17; target at most the VMs started
  outside an agent session, read from the `vms:` line of `mix gatehouse.heavy
  status` (task 3.1). Falsified by a reading where a VM an agent session
  started lacks the flag.
- Lines added: about 30 of code and 100 of tests, read from `git diff
  --stat` of the landing; budget 200.

## Impact

- gatehouse_openspec: `priv/claude_plugin/scripts/session-start.sh` gains
  the env-file line.
- gatehouse: `Gatehouse.Budget.Schedulers` gains the VM count over a process
  list; `mix gatehouse.heavy status` prints it.
- docs: `docs/measurements/2026.md` and `docs/agents/measurements.md` get the
  readings of task 3.1.

## Consumers

- Lagrange itself: `.claude/settings.json` enables the `gatehouse-openspec`
  plugin, so every session in this repository gets the line.
  Cost: one hook line and one status line; no option.
  Escape hatch: `ERL_AFLAGS` with any `+sbwt` value before the session
  starts; the hook keeps it.
- RESHER: its sessions start through its own `SessionStart` hook, not this
  plugin, so its agents' VMs keep busy-waiting until RESHER enables the
  plugin or writes the same line; the census line shows which it is.
  Cost: none in code.
  Escape hatch: as above.
