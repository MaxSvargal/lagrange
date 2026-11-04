## Why

A product that moves onto Lagrange finds that some of its own requirements
are now met by the platform: sign-in, invitations, tenant isolation. Its
own tests for them either duplicate the platform's tests or test the
platform through the product. RESHER (change 151, decision D7, scenario
S7) sorts its tests into buckets, and one bucket is "the platform proves
this": the product's scenario stays in its spec, and the proof is a
Lagrange test at the version the product pins.

`Gatehouse.OpenSpec.ScenarioLinks` cannot count that proof today. A
product scenario is linked only by a test in the product's own `trees:`.
`upstream:` (`Gatehouse.OpenSpec`, settings) lets a product's test key
name a platform requirement, but nothing lets a platform test link a
product scenario. So the product either keeps a duplicate test or puts
the scenario in its `unlinked:` baseline, where a platform change that
deletes the proving test goes unnoticed.

## What Changes

- **A coverage map.** `openspec: [coverage:]` names a file whose rows each
  say: this product scenario is proven by this platform requirement or
  scenario.
- **ScenarioLinks counts a row as a link** when the living specs of an
  `upstream:` root (the checkout the product pins) hold the row's platform
  id. The platform's own gate already fails when a scenario its specs hold
  is keyed by no test (`testing/FR-943/S3`), so the product does not read
  the platform's tests.
- **A row that no longer holds fails.** When a bump of the pinned version
  retires the platform id, or the product retires its scenario, the
  product's gate fails and names the row.

## Non-Goals

- Copying platform tests into the product, or running them in the
  product's suite. The platform's own gate runs them.
- Rewriting a product's `Fault-injection:`/`Caught-by:` records for a test
  it deleted. The record gate that reads them is the product's.
- A pinned ref per row. The upstream root is the pinned checkout, so a
  row needs no ref of its own.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-1006` (a coverage row links a
  product scenario to a platform test) and `verification/FR-1007` (a
  coverage row that no longer holds fails).

## Impact

`packages/gatehouse_openspec`: `scenario_links.ex` reads the map, and the
`openspec:` settings gain `coverage:`. A product with no `coverage:`
setting sees no change.

## Consumers

one (incubating)

RESHER links its "the platform proves this" bucket through the map.

Cost: one setting and one file read in a check that already reads the upstream roots.
Escape hatch: set no `coverage:`, and keep the product's own test or an `unlinked:` row.
