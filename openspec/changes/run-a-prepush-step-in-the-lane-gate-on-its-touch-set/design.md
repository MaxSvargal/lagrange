## Context

A product's two gates are `precommit`, run at each task commit by the
hook and by the lane gate on the check host, and `prepush`, run by the
train. A step that is right to keep out of task commits (it is normally
red between two tasks of one change) is then first run by the train. The
lane gate judges a whole lane, the point where such a step should be
green, but it runs only `mix precommit`
(`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:1076`).

## Evidence

MEASURED 2026-11-26 on 130.17.17.61 (dev1, lane uicovpre-1126, report
`~/lanes/uicovpre-1126.md`), from dev2's train records read with
`sudo -n -u dev2`:

| Branch | Queued (entry id, UTC) | Red alone (red-alone.tsv) | Queue minutes | Red step | Violations |
| --- | --- | --- | --- | --- | --- |
| `lane/08b-1125` | 2026-11-25 21:23:37 | 2026-11-25 21:41:05 | 17.5 | `resher.ui.reachability` | 36 |
| `land/rswave2-1126` | 2026-11-26 06:47:30 | 2026-11-26 07:28:12 | 40.7 | `resher.ui.reachability` | 139 |

Both prepush logs (train 12 and train 18) end on `violations: N` and
`exit=1` right after the step: no other step was red. They are 2 of the 3
red-alone RESHER verdicts in the record; the third (`land/rswave-1126`)
had no reachability finding. Baseline: 2 prepush-only reds and 58 queue
minutes in about 10 hours, 2026-11-25 21:23 to 2026-11-26 07:28 UTC. The
brief that started this lane counts about an hour of queue time each,
which includes the train before the alone run; the records above count
only from the entry to the alone verdict, so they are a lower bound.

The cost of the step on a lane, measured on 130 at load average 37 to
40 on the RESHER base clone (origin/main 5cd94939), `MIX_ENV=test`,
`ELIXIR_ERL_OPTIONS="+S 2"`, warm build:

- `mix resher.ui.reachability --base origin/main`: 1 min 53 s wall,
  1 min 34 s user, exit 0, `reachability: no violations`. A bare `mix
  run` boot of the same project took 15 s of that.
- `mix resher.coverage --check`: 27 s wall, exit 0. It reads the scenario
  results `mix test` writes, so in a lane gate it is meaningful only after
  the tests; it is not the step of the two reds.

RESHER's own measurement of the reachability step on a laptop is 1.7 s
(its `docs/agents/measurements.md`); the minutes on 130 are the load, not
the step.

## Decisions

### D1 A lane step is a prepush step, verbatim

An entry of `lane_steps:` is `{name, touch: [glob]}`. `name` must equal
one element of the product's prepush: an entry of the `prepush` alias
when the product's gate module bridges to its aliases, else the name of a
step `Gatehouse.Gates.steps(:prepush)` returns. Anything else is refused
naming the prepush steps. The task runs the same command with the same
arguments, `mix NAME` for an alias entry and `mix gatehouse.step NAME`
for a gatehouse step, in `MIX_ENV=test`. A lane step can never be a
lighter variant of the train's step.

### D2 It runs when a lane is judged, never at a task commit

`mix gatehouse.lane.steps` is run by `lagrange-lane-gate REPO precommit`
after a green `mix precommit`, and by hand before bundling. The pre-commit
hook and `mix gatehouse.run precommit` do not call it, so a product that
keeps a step out of task commits keeps it out.

### D3 The touch set decides whether it runs, not what it judges

The changed paths are those from the merge base of HEAD and the base
(`Gatehouse.Base.ref/1`) to HEAD. An entry runs when one of them matches
a `touch:` glob, and is reported `unaffected` otherwise. A step that runs
judges the whole tree, as in the train: main passed it in its last train,
so its red on a lane is the lane's. An entry without `touch:` runs on
every lane.

### D4 Measured in events, reported per week

When a prepush ends red and every red step is outside the product's
precommit (and outside `lane_steps:` for that branch's touch set), the
gatehouse appends `prepush_only_red` to `Gatehouse.Events` with the red
step names as keys and `queued_s`, the seconds from `GATEHOUSE_QUEUED_AT`
(the train sets it to the queue entry time) or else from the heavy run's
enqueue to the verdict. `mix gatehouse.lane.steps --report [--days N]`
prints per ISO week the count and the queue minutes. The target after
RESHER adopts the setting: no `prepush_only_red` on a step listed in its
`lane_steps:` over two weeks.

## Risks / Trade-offs

- The lane gate grows by the listed steps' time when they are touched:
  about 2 min for RESHER's reachability on a loaded host. The wall time of
  a precommit lane gate run is not changed by this change; a product that
  lists a slow step and runs over it sees the wall, as today.
- A lane that ends between an action and its screen is now red at its
  lane gate instead of in the train. That is the point; the product's own
  rows (`debt`) are how such a lane says so.
- The prepush-only event needs the list of precommit steps; for a product
  with a gate module bridging to aliases it is read from the `precommit`
  alias, so a renamed alias entry counts as prepush-only until both
  lists name it.
