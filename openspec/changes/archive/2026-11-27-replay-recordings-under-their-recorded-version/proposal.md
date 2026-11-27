## Why

A request key holds the executor's version, and the model executor's version
is a digest of the `claude` binary on the host
(`packages/lagrange_engine/lib/lagrange/engine/executor/request.ex:94`). A golden set recorded on one
host missed every key on a host with another binary, so the Axonn golden-set
check failed on the gate host and sits in its main-failures ledger.

The operator, 2026-11-24, approved option (a): `Recording.Fixtures.replay/2`
runs its replays under the version in the recordings' headers, for those runs
only and with no global state.

## Evidence

- 2026-11-24, Axonn prepush on the gate host: the golden-set check missed
  every recorded key; its row stands in Axonn's
  `ops/baselines/main_failures.tsv` under
  `replay-the-golden-set-on-any-host`.

## What Changes

- `Lagrange.Engine.Executor.dispatch/4` in `:replay` keys a call under the
  version of the executor's recordings imported for the run, when it has any.
- `Lagrange.Engine.Executor.Recording.imported_version/3` reads that version.
- `engine/FR-419` gains scenario S4.

## Non-Goals

- Changing the key in `:live` or `:record`: a new binary still records new
  keys, so a changed harness is still a changed request.

## Decisions

- 2026-11-24, operator: option (a), replay under the recorded version, scoped
  to the run, no global state. Recorded here as given.
