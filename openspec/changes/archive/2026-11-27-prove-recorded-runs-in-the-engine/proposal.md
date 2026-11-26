## Why

Axonn keeps two promoted tests, `agents/FR-420` and `agents/FR-421`, because Lagrange proves only keep, replay and cross-tenant refusal of a recorded run (`engine/FR-614`, `packages/lagrange_engine/test/lagrange/engine/recorded_runs_test.exs:2`). The rest of the recorded-run behaviour is engine behaviour too: what a failed store costs, what a run with no mode does, who may record, what a miss names, who may replay and how a served call is accounted.

Operator (2026-11-26): approved finishing the move leftovers, platform included.

## What Changes

- **The engine suite proves the rest of recorded runs** (`engine/FR-622`), eight scenarios in engine terms over the counting executor:
  - `S1` one recording per call, `S2` a failed store costs only the recording, `S3` a run with no mode is live, `S4` only the house tenant records;
  - `S5` a replay reaches the recorded state, `S6` a miss names the key and the differing component, `S7` a live origin cannot replay, `S8` a served call is not spend.
- **The studio account backfill is an operator command**: the kernel's `operator_commands/0` lists `operators.backfill_studio_accounts`, with a test that `mix lagrange.op` lists it. The same row is in `finish-the-extension-surface-for-products` (`platform/FR-323`); whichever change lands second drops its copy.

No engine code changes: each behaviour already holds and was untested in Lagrange.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `engine`: one requirement, next to `engine/FR-614`.

## Impact

- `lagrange_engine`: `test/lagrange/engine/recorded_run_modes_test.exs`; `test/support/recorded_runs.ex` gains `admit/4`.
- `lagrange_kernel`: one row in `Lagrange.PlatformKernel.operator_commands/0` and `test/lagrange/operator_commands_backfill_test.exs`.
- Axonn retires `agents/FR-420` and `agents/FR-421` in its own change.

## Non-Goals

- Changing how a run is recorded or replayed.
