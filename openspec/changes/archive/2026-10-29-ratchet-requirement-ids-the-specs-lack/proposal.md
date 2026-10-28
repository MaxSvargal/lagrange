## Why

Lagrange's code cites requirement ids that no Lagrange spec holds. Counted
over `packages/`: `agents/` 683 references, `design/` 327, `studio/` 292,
`routing/` 89. Lagrange has no spec for any of those namespaces; they are
axonn's. In namespaces Lagrange does hold, the code cites axonn's numbers:
`lagrange_host` cites `deployment/FR-079` to `FR-091`, and gatehouse's shell
rule tests are keyed `deployment/FR-075/S2` and `FR-076/S2`, while
Lagrange's deployment spec ends at `FR-072`.

So a reader following an id lands in another repo, and a new Lagrange
requirement can take a number the code already uses for something else.
This review hit that: three new deployment ids had to move to `FR-093`
onward. `orphan_key` catches only test keys, and only in test titles and
subjects, not moduledocs.

Depends on: none.

## What Changes

- `gatehouse.openspec.check` reports each requirement id cited in tracked
  source whose namespace and number no living spec or active change holds,
  by namespace with counts.
- A ceiling file holds today's count per namespace. A rise fails; a fall
  prints the new ceiling.
- `gatehouse.openspec.id_next` skips numbers the source cites, so an id
  never collides with a citation.

## Non-Goals

- Moving axonn's requirements into Lagrange now. Each extracted package's
  change brings its own namespace's requirements; the ratchet shows what
  is left.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-298`, requirement ids cited in source are
  held by a spec, under a falling ceiling.

## Impact

`Gatehouse.OpenSpec.ScenarioLinks` or a sibling check,
`Gatehouse.OpenSpec.IdNext`, one ceiling file.

## Consumers

- Lagrange: ceilings from today's counts.
- axonn: its source cites Lagrange namespaces after the extraction, and the
  same check counts those it no longer holds.

Cost: one check over text. Escape hatch: the ceiling.
