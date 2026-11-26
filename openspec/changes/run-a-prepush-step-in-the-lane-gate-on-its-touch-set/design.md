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

Added 2026-11-26 by lane archdrafts-1126 (130.17.17.61, dev1), read only
from `/home/dev2/orch/trainq/events.log` and the prepush logs beside it
with `sudo -n -u dev2`:

- 55 lines of kind `RED`, `BISECT` or `HELD-RED` from the first daemon
  start, 2026-11-24T15:33:39Z, to 2026-11-26T14:20:23Z (the brief that
  extended this change counted 51 for two days).
- train57-1126: `RED` at 2026-11-26T13:28:55Z, then `BISECT`;
  `/home/dev2/orch/prepush-train57-1126.log` holds two sobelow
  `Misc.BinToTerm` findings, in `doctests.ex` line 134 and
  `dsl_examples.ex` line 81 of the `gatehouse` package (files a lane of
  that train adds; they are not on main). Its lanes had
  passed the lane gate precommit, which scans no sobelow finding of that
  kind on 178.
- rstrain21-1126 (RESHER): `RED` and `HELD-RED` at 2026-11-26T13:38:04Z;
  its log holds `fails alone on rerun 1 of 3`, line 262 of
  `staging_release_test.exs` in the contract directory of the archived
  RESHER change `2026-11-21-173-run-release-on-staging-host`.
  The brief names the 192 gate test inventory red of the same train.
- rstrain18-1126 (RESHER): `RED` and `HELD-RED` at 2026-11-26T07:28:12Z,
  `violations: 139` (the reachability red of the table above).
- The train already runs one cheap stage before its prepush, the bridge's
  `CHEAPCHECK` (for train57: `CHEAP-OK ... secs=205
  openspec.check=ok:203.6s`). The platform's list for it is the `cheap:`
  key of `coding-loop/FR-455` (`prove-landings-in-measured-batches`,
  approved), read by the train's merged-tree check (`coding-loop/FR-896`,
  `check-a-trains-merged-tree-before-its-slow-steps`, approved) and by
  `mix gatehouse.handback --cheap` (`gates/FR-082`,
  `hold-a-lanes-push-on-the-cheap-checks-of-its-merge`, approved). None of
  them is read by the lane gate on the check host.
- Heavy train runs take 25 to 75 minutes (the brief); a red found by the
  lane gate costs the lane its gate time only.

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

### D5 The train's cheap list runs first, from the same key

`mix gatehouse.lane.steps` reads the product's `cheap:` list through
`Gatehouse.Config`, the reader the lander uses for `coding-loop/FR-455`,
and runs each entry on a throwaway merge of HEAD with the base, every
entry to its end, before the `lane_steps:` entries. A merge that conflicts
is red naming the paths. The list is not copied into the lane gate script
or into `lane_steps:`: one key, two readers, so a step added for the train
is a lane gate step the same day. An entry of `cheap:` is checked against
the prepush as D1 checks a lane step. Alternative: the lane gate calls
`mix gatehouse.handback --cheap`. Rejected: that task records a
`handback-cheap` verdict for the hand-back and takes no seat, while the
lane gate runs on a seat under its wall; both call the same runner
function.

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
