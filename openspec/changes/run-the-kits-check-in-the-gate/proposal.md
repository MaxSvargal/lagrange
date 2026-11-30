## Why

`derive-verification-from-declarations` makes the kits check part of
`testing/FR-1267` and its design names it "a gate step in the checks
lane" (`openspec/changes/archive/2026-12-01-derive-verification-from-declarations/design.md:174`).
Stage 1 ships the check as a function, `LagrangeTestKit.Kit.check/1`
(`packages/lagrange_test_kit/lib/lagrange_test_kit/kit.ex:91`), and nothing
in a gate calls it: a kit whose law loses its mutant, or a package that
gains an extension with no kit, stays green until someone runs the
function by hand. The inventory got its task
(`packages/lagrange_test_kit/lib/mix/tasks/lagrange_test_kit.inventory.ex:25`);
the check did not.

## What Changes

- **`mix lagrange_test_kit.kits` (`testing/FR-1542`).** It runs the kits
  check over the project's applications and prints one line per finding.
  It reports and passes until the project sets `kits: :gate`, then a
  finding fails it.
- **A precommit step.** The workspace's checks lane runs the task in
  Lagrange in gate mode; a product turns it on with its preset.

## Non-Goals

- What a kit must hold: `testing/FR-1267` decides that.
- The inventory's gate mode (`testing/FR-1268`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1542` (added).

## Impact

- `lagrange_test_kit`: one mix task over `LagrangeTestKit.Kit.check/1`.
- `ops/lib/gates.ex`: one step in the checks lane.

## Consumers

- Lagrange's own packages (`packages/lagrange_resource/test_kit/lagrange/resource/test_kit/kit.ex`): the first kit; the step keeps its parts whole.
  Cost: one step of a few seconds in precommit.
  Escape hatch: the step reports only until `kits: :gate` is set.
- RESHER through its pin: the same task under the product preset, once its domains run kits.
  Cost: one preset line.
  Escape hatch: as for Lagrange.
