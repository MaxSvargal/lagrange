## Why

`ops-dedupe` moved the context-graph checks into `gatehouse.graph` and
deleted `Ops.DomainGraph`, `Ops.ContextExports` and their baselines
`ops/baselines/domain_graph.tsv` and `ops/baselines/context_exports.tsv`.
Four requirements still name them, so `spec_refs.baseline` carries five
drift rows for names nothing defines.

## What Changes

- `platform/FR-012/S1`: an upward edge is returned by
  `Gatehouse.Graph.Contexts.upward/2`.
- `platform/FR-031`: the ceilings live in the file `graph: [ceilings:]`
  names, and `mix gatehouse.graph` reports a context whose listed count
  differs from its ceiling.
- `verification/FR-050/S3`: the conflicting baseline row is a
  `compile_connected.tsv` row.
- `verification/FR-067`: a product's tree is measured through
  `graph: [root:]` and names a framework module only when a resolved
  dependency's `api.snapshot` lists it; Lagrange's ops suite measures its
  own packages through `Gatehouse.Graph.measure/2`. S3 describes Axonn's
  `graph: [root:]` section.
- The five drift rows leave `ops/baselines/spec_refs.baseline`.

## Non-Goals

- Any code change: the checks already behave as the new text says.
- Linking these scenarios to tests; they stay in
  `unlinked_scenarios.baseline`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: FR-012, FR-031.
- `verification`: FR-050, FR-067.

## Impact

- `openspec/specs/platform/spec.md`, `openspec/specs/verification/spec.md`,
  `ops/baselines/spec_refs.baseline`.
