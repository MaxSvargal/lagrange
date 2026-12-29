## Why

Axonn proves `agents/FR-420` and `agents/FR-421` (recorded and replayed
runs) in its own suites, against code that lives in `lagrange_engine`.
The ask was to extend `engine/FR-614` with scenarios S2 to S4 of each.
Most of that is done: `engine/FR-622` (archived 2026-11-27,
`prove-recorded-runs-in-the-engine`) proves an unstorable recording,
a live run, the house-tenant rule, a miss with zero executor calls, the
replay-origin rule and a replayed invocation's origin, figures,
`reported?` and recording, with no new spend, in
`recorded_run_modes_test.exs`.

Two clauses of `agents/FR-421` remain proven only in Axonn
(`axonn@f3157eb6e:openspec/specs/agents-records/spec.md:974`):

- S2: a miss caused by a changed **prompt version** names that
  component; the engine's test changes the stage's output kind instead.
- S4: the replayed run's stages carry the **same account** as the
  recorded run's, and the tenant's spend counts the recorded cost once.

## What Changes

- **`engine/FR-624`.** Two scenarios in the engine suite, beside
  `engine/FR-622`, close those clauses. `engine/FR-614` (in the
  approved `give-the-test-kits-engine-and-hosting-builders`) is left
  as it is.

## Non-Goals

- Re-proving what `engine/FR-622` proves.
- Axonn's tests: once this lands Axonn can drop its copies.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `engine`: `engine/FR-624`.

## Consumers

- Axonn: `apps/axonn/test/promoted/replay_runs_from_recordings/record_and_replay_test.exs`
  and `record_runs_only_in_the_house_tenant/record_only_in_house_test.exs`
  can go once the engine proves every clause.
- Lagrange: `packages/lagrange_engine/test/lagrange/engine/recorded_run_modes_test.exs`
  proves every clause where the code lives, so an engine change that
  breaks one fails in Lagrange first.

Cost: two tests.
Escape hatch: none needed; no behaviour changes.

## Impact

- `packages/lagrange_engine/test/lagrange/engine/recorded_run_modes_test.exs`
  and its support module.

## Evidence

Read on Lagrange 46282fbd4c and Axonn `deploy-axonn-with-the-framework-scripts`, 2026-12-03.

| What | Where |
|---|---|
| What the engine already proves | `openspec/specs/engine/spec.md:1263` (`engine/FR-622`), `packages/lagrange_engine/test/lagrange/engine/recorded_run_modes_test.exs:32` to `:150` |
| The miss is proven on the output kind | `packages/lagrange_engine/test/lagrange/engine/recorded_run_modes_test.exs:103` to `:118` |
| The miss names components | `packages/lagrange_engine/lib/lagrange/engine/executor/recording.ex:102` to `:121`, `:348` |
| `engine/FR-614` (approved, untouched) | `openspec/changes/archive/2026-12-29-give-the-test-kits-engine-and-hosting-builders/specs/engine/spec.md:40` |
| Axonn's clauses | `axonn@f3157eb6e:openspec/specs/agents-records/spec.md:934` to `:946`, `axonn@f3157eb6e:openspec/specs/agents-records/spec.md:974` to `:991` |
