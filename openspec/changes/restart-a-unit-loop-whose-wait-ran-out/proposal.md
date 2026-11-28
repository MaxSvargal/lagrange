## Why

The brief for this change said a red `mix prepush` verdict counts as a run
crash. It does not. A red finish gate goes to `finish_red`
(`packages/lagrange_loop/lib/lagrange/loop/runner.ex:625`), which repairs
findings the agent owns and parks the rest. The server's prepush units end
with `"$verdict" end ... || true`
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-prepush:588`),
so their unit exits 0 on a red verdict too.

The misclassification in that area is a wait that runs out. The finish
gate's wait for a heavy-run slot exits `{:shutdown, 75}`
(`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1582`), and so does the
wait for a turn slot (`packages/lagrange_loop/lib/lagrange/loop/accounts.ex:111`).
`coding-loop/FR-012` says the loop then exits 75 and its unit starts it again
from its branch
(`openspec/changes/stabilize-the-loop-and-main-gate/specs/coding-loop/spec.md:176-180`),
and the unit has `RestartForceExitStatus=75`
(`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1103`). But
`Watch.guarded` (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1924`)
catches every exit of the run, records it as a crash of class `change` and
marks the loop failed. `mix lagrange.loop` then exits 1
(`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:1584`), so the unit
never restarts it. A heavy-run wait that ran out on a busy host ends the
change's loop as a crash.

Metric: `crashed` events whose reason is `{:shutdown, 75}` in loops their
unit ran. Target 0.

## What Changes

- In a loop its unit runs (`Watch.run_started/3`), an exit
  `{:shutdown, 75}` of the run is no crash: no `crashed` event, no outcome,
  and the unit process exits 75 for the unit to start it again
  (`coding-loop/FR-670`).
- Every other exit or error of the run stays a crash, with its class, as
  `coding-loop/FR-324` says.

## Non-Goals

- Changing how a red finish gate is repaired or parked.
- The in-process start without `systemd-run`, which has no unit to restart
  the loop.
- The prepush unit scripts and their verdict rows.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-670` (added), a unit loop whose wait ran
  out exits 75 and is no crash.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/watch.ex` (`run_started/3`, `guarded`).
- Test: `packages/lagrange_loop/test/lagrange/loop/unit_wait_ran_out_test.exs`.
- Apps: lagrange_loop.
