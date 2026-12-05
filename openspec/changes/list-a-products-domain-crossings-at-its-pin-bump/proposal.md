## Why

`verification/FR-1252` adds the step `domain_boundaries` to the product
preset (`packages/gatehouse/lib/gatehouse/preset.ex:22`). On a product
whose domains declare no boundary it fails each domain, and once more per
domain where the project does not run the boundary compiler
(`packages/gatehouse/lib/gatehouse/domain_boundaries.ex:62`). The
requirement says an existing crossing is listed once as an opt-out, and
nothing lists it: the rows of the `boundary:` exemptions file
(`packages/gatehouse/lib/gatehouse/domain_boundaries.ex:155`) are written
by hand. So the first commit after the pin that carries the step is red
for a person who changed nothing: in RESHER, Reelsberry and Axonn until
someone writes rows there (named as a risk by lane derive2c-1125,
2026-11-25; not yet run in any of the three).

## What Changes

- **`mix lagrange.upgrade` lists the crossings the product has
  (`verification/FR-1422`).** When the step arrives with a bump, the
  upgrade runs the step's check on the product and appends one row per
  file it names, `path<TAB>existing at <ref>`, to the exemptions file. The
  bump's own commit is green, a domain added later is checked, and the
  rows are the debt the product pays down.
- The same writer stands alone as `mix gatehouse.domain_boundaries --write`
  for a product whose pin moved without it.

## Non-Goals

- Boundaries for a product's existing domains. `mix gatehouse.boundary.adopt`
  (`verification/FR-092`) does that when a product wants it.
- Other steps a preset gains. Each brings its own rows or none.
- A domain of `use Lagrange.Domain`, which the step does not read
  (`packages/gatehouse/lib/gatehouse/domain_boundaries.ex:39`): its wrapper
  already requires a `boundary:`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-1422` (added).

## Impact

- `gatehouse`: `Gatehouse.DomainBoundaries.write/2` and its task.
- `lagrange_gen`: one step of `mix lagrange.upgrade`'s finish.

## Consumers

- RESHER, whose bump runs `packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex`: a green first commit with no hand-written row.
  Cost: one generated file to review in the bump's diff.
  Escape hatch: `skip:` of the step in `.gatehouse.exs` with a reason.
- Reelsberry and Axonn at the same bump: as for RESHER.
  Cost: as for RESHER.
  Escape hatch: as for RESHER.

## Open Questions

None.
