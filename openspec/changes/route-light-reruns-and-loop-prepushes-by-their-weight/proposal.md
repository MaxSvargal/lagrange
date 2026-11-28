## Why

A light run, `mix precommit` among them, SHALL NOT wait on a heavy run
(`testing/FR-935`). Two paths of the loop break that rule or its mirror,
and a third lets a held heavy seat stay held while nothing moves:

- An overload rerun (`testing/FR-1349`) of a precommit step on a remote seat
  is sent as the gate `step:NAME`
  (`packages/gatehouse/lib/gatehouse/gates/overload.ex:253`), and
  `lagrange-lane-gate` runs every `step:NAME` inside `mix gatehouse.heavy`
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:740`,
  `deployment/FR-422`). The rerun
  of one light step so waits behind every prepush queued on the check host.
- A loop staging prepush (`packages/lagrange_loop/lib/lagrange/loop/staging.ex:343`) runs `mix gatehouse.run prepush` on the loop host and
  takes a local heavy seat through `Gatehouse.HeavyRun.hold/3`. Only the
  heavy queue's admission calls `Gatehouse.HeavyRun.Route.decide/4`
  (`packages/gatehouse/lib/gatehouse/heavy_run/queue.ex:965`), and
  `Lagrange.Loop.Gate` routes only `precommit`
  (`packages/lagrange_loop/lib/lagrange/loop/gate.ex:143`, `coding-loop/FR-723`,
  design D5), so a staging prepush never goes to a check host that would finish it
  first, and it waits for and holds a seat of the loaded loop host.
- The bound of a holder (`testing/FR-1416`) counts every line the run
  prints as activity, its own wait notes (`heavy run: LABEL is waiting for
  HOLDER`, every 60 s, `packages/gatehouse/lib/gatehouse/heavy_run.ex:367`)
  included, so a run
  that holds its seat while it only waits on another seat is never quiet.
- `lagrange-lane-gate` takes a lane-gate seat
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:627`)
  before a heavy gate waits in `mix gatehouse.heavy`
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:739`),
  so prepushes queued behind the host's heavy seats hold every lane-gate
  seat and a precommit routed there is refused as busy.

## Evidence

- dev1, 2026-11-21, RESHER loop, gate log
  `0db9e9ea-precommit-8939787-2.log`: a precommit step failed over the
  ceiling, and its rerun went to check-178 (`rerun (check-178, load
  14.86/48, 4551 s)`). The rerun's log shows `heavy run
  1795287529783150-a39c: queued`; its tests took `Finished in 2187.5
  seconds`, so about 2360 s of the 4551 s were spent in the heavy queue
  behind prepushes.
- dev1, 2026-11-21, Lagrange loop: the staging prepush `mix gatehouse.run
  prepush --base main --json` (pid 975014, scope
  `lagrange-gate-1f2410118848-1795285742`) waited 2213 s for a local heavy
  seat, took it at 19:06:49Z, and then held seats 47047 and 47050 and the
  host lock 47000 for 74 min at 0% CPU with no child process and no
  connection to check-178, until a person stopped its scope at 20:20Z.
  The waiters' logs name pid 975014 as the holder `since
  2026-11-21T19:06:49Z`. Its own log went with the scope, so which wait it
  sat in is not known. `testing/FR-1416` should have ended it after 30 min
  of silence; a run idle in its own VM holding a lane slot is ended
  (`packages/gatehouse/test/gatehouse/heavy_hold_bound_test.exs`), which
  leaves its wait notes as the likely activity.
- The same day the route of a loop precommit read `check-178 4952 s +
  transport 4 s = 4956 s (2 held, 4 queued, 1 heavy seats, ...)`: the
  prepushes queued on check-178 were counted against a light run, and its
  report named 1 heavy seat while check-178 runs 2. Both were defects of
  approved text, fixed under `coding-loop/FR-723` and `deployment/FR-458`;
  this change covers what the approved text does not.
- 2026-11-22, dev1 gate logs `b7768894-precommit-473acb1.log`,
  `d41ac272-precommit-8fa3720.log` and `228ac46c-precommit-93a5451.log`
  (01:01Z to 01:17Z): each precommit was routed to check-178 and refused
  with `all 8 lane-gate seats of lagrange are busy`, then ran on dev1 at
  load 27 to 45 over a ceiling of 24. check-178's heavy queue at 01:20Z
  held 2 runs and queued 8, six of them from the lane-gate clones
  `lagrange`, `lagrange-3`, `-4`, `-6`, `-7` and `-8`; one seat had been
  held since 2026-11-21T22:04Z.

## What Changes

- **A light gate's rerun stays light** (`testing/FR-1476`). An overload
  rerun of a step of a light gate (`mix precommit`) on a remote seat is sent
  as the gate `precommit-step:NAME`, which `lagrange-lane-gate` runs as
  `mix gatehouse.step NAME --all` in a lane-gate seat under the precommit's
  idle-core floor and wall time, never inside `mix gatehouse.heavy`. A rerun
  of a heavy gate's step stays `step:NAME`, as `deployment/FR-422` says.
- **A run's own wait notes are not activity** (`testing/FR-1477`). The
  holder's bound counts a line as activity only when it is not one of the
  heavy run's own wait notes, so a holder that only waits on another seat
  for `hang_minutes` ends hung, its line naming the seat it waited for.
- **A loop prepush takes the seat that finishes first**
  (`coding-loop/FR-729`). The loop's staging and landing prepush is routed
  as the heavy queue's admission routes a run (`testing/FR-1347`): it runs
  on a check host through `mix gatehouse.remote prepush` when that finishes
  first, else locally, and its verdict is recorded on its tree either way.
- **Heavy runs leave a lane-gate seat to light runs**
  (`deployment/FR-527`). A heavy gate takes a lane-gate seat only while
  heavy gates hold fewer than all seats but one, and is refused at once
  otherwise, so a precommit sent to a check host finds a seat while
  prepushes wait in its heavy queue.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1476` and `testing/FR-1477` (added).
  `testing/FR-1476` narrows the remote rerun of `testing/FR-1349` (in
  `route-heavy-runs-to-the-seat-that-finishes-first`) for a light gate and
  adds a gate to the entry of `deployment/FR-422`; `testing/FR-1477` narrows
  what `testing/FR-1416` (in `name-every-heavy-seat-holder-and-bound-its-hold`)
  counts as output.
- `coding-loop`: `coding-loop/FR-729` (added), which extends the route of
  `coding-loop/FR-723` from the precommit to the loop's prepush.
- `deployment`: `deployment/FR-527` (added), which narrows the lane-gate
  seats of `deployment/FR-422` (in
  `route-heavy-runs-to-the-seat-that-finishes-first`) for heavy gates.

## Non-Goals

- No change to how a prepush or a heavy gate's step runs on a check host.
- No new seat kind: a light rerun takes the lane-gate seats a precommit
  takes.
- No change to the hold and hang bounds' values.

## Metric

- Seconds an overload rerun of a precommit step spent queued on a check
  host: about 2360 s on 2026-11-21; target 0, falsified by a rerun log of a
  `precommit-step:` gate with a `heavy run ...: queued` line.
- Minutes a heavy seat stayed held by a run with no step progress: 74 on
  2026-11-21; target at most `hang_minutes`, falsified by a `heavy_end` of
  `end: hung` later than `hang_minutes` after the last `gate_step` event.
- Loop prepushes run on the loop host while a check host's estimate was
  lower: every one today; target 0, falsified by a route line ending `->
  local` whose remote estimate is the lowest.
- Precommits refused by a check host with `lane-gate seats of REPO are
  busy` while heavy gates held every seat: 3 of 6 dev1 precommits between
  00:45Z and 01:20Z on 2026-11-22; target 0, falsified by such a refusal
  whose holders are all heavy gates.

## Impact

- gatehouse: `Gatehouse.Gates.Overload` (the rerun's gate kind),
  `Gatehouse.HeavyRun.Bound` (what counts as output), `Gatehouse.HeavyRun`
  (its wait notes go through one function `Bound` recognises).
- lagrange_host: `roles/loop_host/files/lagrange-lane-gate` (the
  `precommit-step:NAME` gate).
- lagrange_loop: `Lagrange.Loop.Gate` (routes `prepush` too) and
  `Lagrange.Loop.Staging` (its prepush through the route).
- docs: `docs/agents/testing-runs.md`; `packages/gatehouse/CHANGELOG.md`.

## Consumers

- RESHER: `.gatehouse.exs` declares the precommit whose step reruns on
  check-178, where the 4551 s rerun ran, and the prepush its loop stages on
  dev1.
  Cost: a light rerun takes a lane-gate seat; a staging prepush may run on
  check-178 and pays its transport.
  Escape hatch: `GATEHOUSE_LOCAL_ONLY=1` keeps every run local, as it does
  for the precommit.
- Lagrange: `.gatehouse.exs` declares the same gates, run on dev1 and
  check-178.
  Cost: as RESHER's.
  Escape hatch: as RESHER's.
