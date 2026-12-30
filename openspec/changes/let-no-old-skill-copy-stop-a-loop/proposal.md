## Why

A product can commit copies of the platform's skills with `mix gatehouse.openspec.skills`. On 2026-12-29 a raised pin left such copies behind in RESHER, and the start check of the loop refused every run of the product for nine hours: the copies were on the product's protected paths, so no agent could refresh them, and the watch started and lost a run every four minutes.

Two causes made one old file stop a product:

- the upgrade of the pin does not touch the copies that belong to it, so it lands a product whose next loop start is refused;
- the start check (`packages/lagrange_loop/lib/lagrange/loop/preflight.ex:292`) treats a text one version behind like a missing database.

## What Changes

- **`platform/FR-381`**: `mix lagrange.upgrade` refreshes the recorded skill copies in the same run as the pin, and fails there when a copy was edited by hand.
- **`coding-loop/FR-12440`**: the start check names an old copy as a warning and starts the run.

## Non-Goals

- Removing the copies: a product with no copy already takes the pinned skills by a link in each slot (`coding-loop/FR-10459`).
- The readonly paths of a product: they stay its person's.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-12440`.
- `platform`: ADDED `platform/FR-381`.

## Impact

- `lagrange_gen`, `packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex`: one step before precommit.
- `lagrange_loop`, `packages/lagrange_loop/lib/lagrange/loop/preflight.ex`: the `protocol` check.

## Consumers

- Every product that commits skill copies.
  Cost: one more step of a pin bump, only where `.gatehouse/skills.json` exists.
  Escape hatch: a product that removes its copies and the record has no such step.

## Metric

| Item | Baseline (MEASURED 2026-12-30) | Target |
|---|---|---|
| Hours a product's loop refused every run for a skill copy | 9 | 0 |
