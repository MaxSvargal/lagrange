## Why

On dev1 on 2026-11-16 the train prepush of `land/1116b` (a76f139a) waited
about 41 minutes for a host seat behind two RESHER prepush runs. When it
got the seat, `testing/FR-1234` refused it before its first step, because
main on the mirror had moved from `d90b69eac` to `1a8fabcc1` while it
waited. The relaunch c5e422fa was the same tree plus a clean merge of that
main, which touched no `packages/lagrange_loop/lib` file, and it went to
the back of the line to wait again. The seat clone checks out the branch
and fetches the base when the unit starts. The run then waits for its seat
inside `mix prepush`. So the longer the wait, the likelier the base is
stale when the first step comes, and the refusal throws the whole wait
away. Each time, a person or the orchestrator has to do the merge by hand (design.md, Evidence).

## What Changes

- **A moved base is refreshed inside the seat.** When a `prepush` finds
  its local base behind the mirror after taking its seats, and the unit
  named a refresh command, the gate runs that command. It then runs the
  gate again as a child inside the same seats, so the steps, the affected
  scope and the base line all come from the merged tree. The gate refuses
  only when the refresh fails, or when main moves a third time
  (`testing/FR-1316`).
- **The unit merges main, or refuses on a conflict.** For a branch other
  than `main`, `lagrange-prepush` merges the mirror's main into the branch
  commit with a fixed identity. It does this when the unit starts and on
  each refresh, and it runs the derive phase again on the merge. A merge
  that conflicts ends the run before its first step, with a `stale base`
  verdict that names the main commit and the conflicting paths. A run of
  `main` is never merged (`deployment/FR-416`).
- **A green refreshed run is landable.** The verdict names the merge
  commit and the branch commit it was refreshed from. The unit pushes the
  merge to the branch as a fast-forward, leased on the branch commit, so
  the land tool lands what the gate proved (`deployment/FR-417`).

## Non-Goals

- Changing a run that is already running when main moves. Ending such a
  run is the job of `cancel-prepush-runs-on-a-passed-base`
  (`deployment/FR-402/S1`).
- Rebasing, or resolving a conflict.
- The order or the count of seats (`testing/FR-1231`, `testing/FR-1239`).
- A run of `main`, or a nightly run.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1316` (added).
- `deployment`: `deployment/FR-416` and `deployment/FR-417` (added).

## Metric

- Prepush runs refused before their first step on a moved base that
  merges cleanly. MEASURED 2026-11-16 on dev1: 1 of 257 prepush logs from
  2026-11-14 to 2026-11-16 (a76f139a), after a 2,456 s wait. Its relaunch
  waited again. Target: 0 a week. Falsified by a verdict row of a refusal
  under `testing/FR-1234` whose base merges cleanly into the run's commit
  (`deployment/FR-416/S1`).
- ESTIMATE, not measured: each such event saves its wait (41 minutes for
  a76f139a), the hand merge, and the relaunch's second wait. The longer
  the host-seat waits get, the more often such events happen, because the
  checkout then sits longer before its first step.

## Impact

- gatehouse: `Gatehouse.Gates` (the `prepush` base check before the first
  step), `Gatehouse.Base` (`mirror/1`, which tells a behind base apart from
  a failed fetch), and `Gatehouse.HeavyRun` (a child run inside the
  parent's seats).
- lagrange_host: `priv/ansible/roles/loop_host/files/lagrange-prepush`
  (the merge at checkout, the `--refresh` entry, the derive phase as a
  function both share, the verdict fields and the leased push).
- Depends on `take-heavy-run-turns-across-a-hosts-products`
  (`testing/FR-1231` host seats, which the child must not take again).
- Overlaps the draft `cancel-prepush-runs-on-a-passed-base`: its
  `deployment/FR-402/S2` cancels a queued run that lacks the new main.
  Under this change such a run refreshes when its merge is clean, so S2
  should apply only to a run whose merge conflicts (design, Open
  questions).
