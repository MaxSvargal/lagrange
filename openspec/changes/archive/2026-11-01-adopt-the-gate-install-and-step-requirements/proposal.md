## Why

The product archived a change whose delta targets `verification`, a capability
this repository owns. `verification/FR-081` and `FR-082` are therefore in no
living spec, while `gatehouse` carries the installer, the single-step run and
the runner configs. The text belongs where the code is.

## What Changes

- `verification`: adopt `FR-081` and `FR-082`, keeping their ids. The text names
  no product and is taken as written.
- The existing `gatehouse` tests are tagged with the scenarios they grade.

## Non-Goals

- Changing gate behaviour or writing new tests.
- Making `lefthook` or `phx_new` available where the suite runs.
- Removing anything from the product.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: two requirements added.

## Impact

- `openspec/specs/verification/`.
- Scenario tags in three test files under `packages/gatehouse/test/`.

## Consumers

- A project that installs `gatehouse` reads both requirements through
  `mix gatehouse.install` and `mix gatehouse.step`.
- Cost: spec text and tags; no package behaviour.
- Escape hatch: none needed; nothing here adds a primitive.
