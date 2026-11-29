## Why

A gate the heavy queue routes to a check seat runs attached:
`Gatehouse.HeavyRun.Remote.run/2` streams it, and on a green prepush of a
clean HEAD it calls only `Gatehouse.Gates.record_commit/3`
(`packages/gatehouse/lib/gatehouse/heavy_run/remote.ex:267`), which appends
to the `_build/prepush.passed` ledger
(`packages/gatehouse/lib/gatehouse/gates.ex:1312`). No row reaches
`Gatehouse.Verdicts`. A detached run does record one: `Remote.settle/3`
calls `Gatehouse.Verdicts.record/2` on the ended run's tree
(`packages/gatehouse/lib/gatehouse/heavy_run/remote.ex:414`), and
`Lagrange.Loop.Gate` records one for a precommit it routes itself
(`packages/lagrange_loop/lib/lagrange/loop/gate.ex:162`).

The loop's staging check reads only `Gatehouse.Verdicts.fetch(root, tree,
"prepush")` (`packages/lagrange_loop/lib/lagrange/loop/staging.ex:285`). So a
green prepush routed to a seat is lost to it. On 2026-11-22 RESHER main
`a5c0ed02` passed `mix prepush` through the heavy queue on check-178 in
96 min (run `1795332895141341-c622`, exit 0, "prepush: pass recorded"),
and the staging verdict file still had no row for its tree; the watch kept
its hold on all starts and started its own local prepush of the same tree
on the loaded loop host (RESHER `docs/agents/measurements.md`, `MEASURED
2026-11-22`).

## What Changes

- `Remote.run/2` (the heavy queue's routed run) and `Remote.start/4`
  attached record a `Gatehouse.Verdicts` row, status `ok` with the seat's
  name, when a whole gate (`precommit` or `prepush`) exits 0 on the tree
  this end sent. A green prepush of a clean HEAD still records the HEAD's
  pass as before.
- A red run, a run on another tree than the one sent, and a `step:NAME`
  run record no verdict, as now.

## Capabilities

### New Capabilities

### Modified Capabilities

- `testing`: adds `testing/FR-1487` (a green routed gate records its tree's
  verdict).

## Impact

- `packages/gatehouse/lib/gatehouse/heavy_run/remote.ex`: one private
  helper shared by `run/2` and the attached `start/4`.
- `packages/gatehouse/test/gatehouse/remote_routed_verdict_test.exs`: new.
- Products take it with a pin raise; the loop host takes it with the loop's
  own Lagrange version. No config or role row changes.
