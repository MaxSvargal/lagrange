## Why

A red `prepush` on a product's `main` is the normal state for RESHER and
nothing turns it into repair work. MEASURED 2026-11-25 on 130.17.17.61,
read only (lane rsmainred-1125, report `~/orch/rsmainred-1125.md`, section
6): the staging store of RESHER holds 24 failed and 2 ok `prepush` verdicts
(the last ok is 12cb1111, 2026-11-17), and main 2db917e6 sat red from
2026-11-24 23:02 UTC for the whole of 2026-11-25. The verdict named one
test that failed under load and passes alone; staging logged "staging waits:
prepush failed on 2db917e64013's tree" every 5 minutes and did nothing else.

Three pieces exist and none starts a repair:

- `Staging` reads the `prepush` verdict of the head's tree and, with one
  recorded, returns `{:wait, "prepush failed on ...'s tree"}` and never
  grades that tree again (`packages/lagrange_loop/lib/lagrange/loop/staging.ex:283-295`).
  A flake red therefore holds main until main moves.
- The approved `act-on-every-red-verdict-at-once` (`coding-loop/FR-354`,
  `coding-loop/FR-355`, built in
  `packages/lagrange_loop/lib/lagrange/loop/verdict_react.ex:1-35`) classifies
  rows of the host stream and starts a fix lane for a `code` red. Staging
  records its verdict in the tree-keyed store of `Gatehouse.Verdicts`, not
  in that stream, so the reactor never sees staging's red, and the lane it
  starts is keyed by commit and gate, not declared a fix of a head.
- `Health` keeps one `red_base` item for the orchestrator after the base has
  been red `red_minutes`
  (`packages/lagrange_loop/lib/lagrange/loop/health.ex:95-115`): an alarm,
  not a repair. The run start no longer refuses over a red base
  (`packages/lagrange_loop/lib/lagrange/loop/preflight.ex:11-13`), so a red main is
  waited on, not fixed.

The approved `block-the-next-landing-on-a-red-full-run` stops the next
landing except one declared `--fixes HEAD` and leaves the fix "to the
person's or the lane's"; this change is the one that starts that fix.

## What Changes

- **918: staging puts its `prepush` verdicts in the host stream.** Each
  verdict `Staging` records for a head of `main` is also appended as a row of
  the stream (`deployment/FR-359`) with the commit, the tree, the status and
  the failed steps with their first finding, so the steward and the reactor
  read it like a `lagrange-prepush` row.
- **919: a new steward action `repair` regrades once, then opens one repair
  run.** On a failed `prepush` row of the head of `main`, the action first
  grades the same tree once more, only the failed steps; a pass is recorded as
  the tree's verdict and as a flake row (`testing/FR-1083`), and staging goes
  on. A second failure opens one repair run on a branch `repair/<short head>`
  off that head, whose task is to make the failing files pass without
  changing an assertion, declared `--fixes <head>` so the landing block
  admits it.
- **920: a repair is bounded.** One repair is open per head; the policy
  entry's `limits: [attempts: N]` (default 2) bounds the repairs per head; a
  repair that ends red counts as one; after the last, one item for the
  orchestrator names the head, the files and every attempt. A head that
  moves closes the repair of the old head. While a repair is open staging's
  wait names it.

## Non-Goals

- Reverting a head or choosing which landing broke it
  (`block-the-next-landing-on-a-red-full-run` Non-Goals).
- Changing how `prepush` decides red or how the reactor classifies rows
  (`coding-loop/FR-354`).
- Raising `Gatehouse.Ceiling` or rerunning environment reds: an `env` row
  keeps its hold (`coding-loop/FR-355`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-918`, `coding-loop/FR-919`, `coding-loop/FR-920`.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/staging.ex`: append a stream row
  with each recorded verdict.
- `packages/lagrange_loop/lib/lagrange/loop/steward/policy.ex`: the action
  `repair` and its `attempts` limit.
- `packages/lagrange_loop/lib/lagrange/loop/steward/actions.ex` and
  `packages/lagrange_loop/lib/lagrange/loop/steward/host_actions.ex`: the
  callback and the host's implementation.
- Tests: `packages/lagrange_loop/test/lagrange/loop/repair_red_main_test.exs` (new).

The app touched is `lagrange_loop`; the modules are `Staging` and `Steward`.

## Consumers

- The steward pass on 130.17.17.61, `packages/lagrange_loop/lib/lagrange/loop/steward.ex`,
  for each repository whose policy file holds a `repair` entry (RESHER first).
  - Cost: one regrade of the failed steps and at most `attempts` coder runs
    per red head.
  - Escape hatch: no `repair` entry in `/etc/lagrange/steward.exs` keeps
    today's wait and `red_base` item only.
- `Staging`, `packages/lagrange_loop/lib/lagrange/loop/staging.ex`, which names
  the open repair in its wait.
  - Cost: one appended row per recorded verdict.
  - Escape hatch: the same missing policy entry.

## Metric

| Item | Baseline (MEASURED 2026-11-25) | Target |
|---|---|---|
| Hours main stays red on a flake before any run acts | about 24 (2db917e6, no run acted) | under 1 |
| Hand steps per red head | 1 orchestrator lane (rsmainred) | 0 when a repair passes |
