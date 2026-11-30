## Why

A green gate on the check host does not reach the commands that need it.
`mix gatehouse.lane.push` reads only the verdict store of the checkout it
runs in (`packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_push.ex:71`),
which lives under that clone's common git directory
(`packages/gatehouse/lib/gatehouse/verdicts.ex:4`). On 2026-11-26 it
refused the lanes `seathealth-1126` and `msgcheck-1126` with "no
precommit verdict is recorded for HEAD's tree" although their lane gate on
178 was green. The GitHub pre-push of a RESHER landing needed `mix
gatehouse.passed.import prepush SHA --from
gate@178.172.172.255:/home/gate/lane-gate/resher-4` typed by hand, because
the pre-push hook asks only the local record
(`packages/gatehouse/priv/githooks/pre-push:32`).

The approved change `record-one-verdict-per-tree` makes one store keyed
by tree, settings and rung (`gates/FR-048`), and copies a seat's rows on
demand with `mix gatehouse.verdicts.sync --from SEAT` (`gates/FR-050`).
That is still a pull by hand from one named seat. This change publishes
the rows where every host already looks: the mirror.

The owner approved the proposal on 2026-11-26 (translated: "Yes, apply
them all").

## What Changes

- **Gate hosts publish each verdict row to the mirror (`gates/FR-092`).**
  After a gate run records its row in the verdict store
  (`Gatehouse.Verdicts.record/2`; the `gates/FR-048` row of
  `record-one-verdict-per-tree` once that lands) on a host whose settings
  mark it a gate host, `mix gatehouse.verdicts.publish`
  adds the row as a git note on the judged tree object under
  `refs/notes/gatehouse-verdicts` and pushes that ref to the mirror with a
  compare-and-swap, merging concurrent notes by `cat_sort_uniq`. A
  `prepush` row also names the head it proved. The mirror's
  `pre-receive` accepts an update of that ref only from the accounts the
  fleet lists as gate writers.
- **Every reader reads the published rows (`gates/FR-093`).**
  `Gatehouse.Verdicts.fetch/3` fetches `refs/notes/gatehouse-verdicts`
  from the checkout's mirror remote and reads the note of the tree after
  the local store, so `mix gatehouse.lane.push`, the pre-push hook's `mix
  gatehouse.passed`, the lander and the loop accept a gate host's green
  row. A failed fetch falls back to the local store and says so.
- `mix gatehouse.passed.import` and the hand `verdicts.sync` step leave
  the lane protocol's hand-back.

## Non-Goals

- A new verdict format: a published row is the row the store holds.
- Letting a lane, an agent or the loop write a published verdict.
- Trusting a row whose settings fingerprint differs from the reader's.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `gates`: ADDED `gates/FR-092` and `gates/FR-093`.

## Impact

- `gatehouse`: `Gatehouse.Verdicts` (read of the notes ref), a new
  `Gatehouse.VerdictPublish` and the task `mix gatehouse.verdicts.publish`,
  `usage-rules.md`.
- `gatehouse_openspec`: `Gatehouse.OpenSpec.LanePush` reads through
  `Gatehouse.Verdicts.fetch/3`; the lane protocol skill's hand-back text.
- `lagrange_host`: the `loop_host` role's mirror `pre-receive` (writer
  list) and the `lagrange-lane-gate` script, which publishes after a run.
- Tests: `packages/gatehouse/test/gatehouse/verdict_publish_test.exs`,
  `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_push_published_test.exs`,
  `packages/lagrange_host/test/loop_host_verdict_ref_writer_test.exs`
  (new).

The apps touched are `gatehouse`, `gatehouse_openspec` and
`lagrange_host`; the `lagrange_host` role is `loop_host`. No resource
module is touched.

## Consumers

- RESHER and every product: their pre-push (`packages/gatehouse/priv/githooks/pre-push`) reads the published row at
  the next gatehouse pin raise; no product file changes.
- The orchestrator's bridge `~/orch/trainq.sh` stops importing passes.

Cost: one notes ref on the mirror, one mix task, one read path in the verdict store, one hook writer list.
Escape hatch: an unreachable or empty notes ref leaves every reader on its local store, as today.

## Metric

- `hand_verdict_imports`: runs of `mix gatehouse.passed.import` or `mix
  gatehouse.verdicts.sync` named in lane reports per day. Baseline: at
  least 1 on 2026-11-26 (RESHER `resher-4`). Target 0, falsified by a lane
  report that names one after task 3.2.
- `lane_push_refused_green`: `lane.push` refusals for "no precommit
  verdict" on a tree a gate host passed. Baseline 2 on 2026-11-26
  (`seathealth-1126`, `msgcheck-1126`). Target 0.

## Open Questions

- Push from the gate host or pull from the loop host? Options: (a) the
  gate host pushes the notes ref after each run; (b) a loop host timer
  fetches the seats' stores and writes the notes. Recommendation: (a),
  no polling delay, and the writer is the host that judged.
- Notes on the tree or one ref per tree (`refs/gatehouse/verdicts/TREE`)?
  Options: (a) one notes ref, concurrent writers merged by
  `cat_sort_uniq`; (b) one ref per tree, no merge but thousands of refs.
  Recommendation: (a); design D2 names the retry bound.
