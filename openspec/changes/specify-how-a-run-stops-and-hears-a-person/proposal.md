## Why

The engine has 30 requirements for about 58,000 lines of `lib`. Task 3.1 of
`specify-the-core-before-more-tooling` listed its public modules that cite
none (`../specify-the-core-before-more-tooling/residue/engine.md`). The
first group is how a run stops and how a person's sentence reaches it:
`Cancellation` and `Directives` are tested and run in every product, yet
their tests cite retired ids (`FR-060` to `FR-066`, `agents/FR-092`,
`agents/FR-468`). A reader of the engine spec finds no rule for either. It
comes first because both guard what a person sees: a run that keeps
working after Stop, or a sentence delivered twice or silently lost.

## What Changes

- `engine/FR-564`: a cancelled run stops all its work and records one cause.
- `engine/FR-565`: cancelling is idempotent, and a run that ended another
  way says so.
- `engine/FR-566`: a tenant leaving active, a deleted thread or a stopped
  parent stops the runs under it.
- `engine/FR-567`: a person's sentence reaches the run's next boundary
  exactly once, or is accounted as undelivered.

Residue only: the states, causes and attributes stay in the Ash
declarations.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `engine`: adds `engine/FR-564` to `engine/FR-567`.

## Impact

- `packages/lagrange_engine` tests: tags move to the new ids, and two
  scenarios gain a test.
- No `lib` change.

## Non-Goals

- Stage leases, admission, gates and the other groups in the residue list.
  Each lands as its own change.
- Renaming the retired ids in moduledocs beyond the modules named here.

## Consumers

- People reading the engine spec.
  Cost: none; the behaviour exists.
  Escape hatch: none needed.
- Products are not affected.
