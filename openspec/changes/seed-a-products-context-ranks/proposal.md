## Why

The gate that ranks a product's clusters already exists. `Gatehouse.Graph`
checks layers, ranks within a layer, exports and a baseline of today's
edges (`packages/gatehouse/lib/gatehouse/graph.ex:73` to `:82`).
`Gatehouse.Graph.Contexts` reads each context's layer and rank
(`platform/FR-091`), and `mix gatehouse.graph --write-baseline` records
today's edges.

No product uses ranks:

- axonn declares 7 contexts, all `layer: :l3`, none with `rank:`
  (`ops/contexts.exs:11` onward). It holds 24 baseline edges in
  `ops/baselines/domain_graph.tsv`.
- reelsberry declares 3 contexts with no layer and no rank
  (`contexts.exs:1` to `:5`), so only export checks run.
- `mix gatehouse.install` writes no `graph:` section. A new product starts
  with no context check at all.

A product's clusters, such as RESHER's catalogue, stock, sales and
ledgers, need an order inside one layer, so that a lower cluster never
names a higher one. Writing ranks by hand for an existing graph either
breaks the gate or invents an order. Today's edges already define one.

Depends on: none.

## What Changes

- `mix gatehouse.graph --seed-ranks` gives each context without a `rank:`
  a rank taken from today's edges. Each context ranks above the contexts it
  names. Contexts on a cycle share a rank. A rank written by hand is never
  changed.
- The same run writes the edges that break the seeded order into the
  baseline, so the gate passes on day one and the baseline only falls.
- `mix gatehouse.install` writes a `graph:` section with `root:`,
  `namespace:` and a contexts file. The file holds one entry per directory
  under the product's `lib/<app>`, seeded as above.

## Non-Goals

- A new layer kind for product clusters. A cluster is a context, and its
  order is its rank, both of which already exist.
- Choosing a product's real order. The seed records today's order. The
  owner raises or lowers ranks by hand afterwards.
- Changing what `rank` checks.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: adds `verification/FR-997` (ranks seeded from today's
  edges) and `verification/FR-998` (install writes a seeded graph).

## Impact

- `packages/gatehouse`: one flag on `mix gatehouse.graph`, and one section
  in `mix gatehouse.install`.
- Products: an existing product changes only when it runs the flag. A
  `.gatehouse.exs` that already exists is left as is, as `gatehouse.install`
  does today.

## Consumers

- axonn: `ops/contexts.exs`, whose 7 contexts gain seeded ranks, with
  `ops/baselines/domain_graph.tsv` as the baseline.
- reelsberry: `contexts.exs`, whose 3 contexts gain ranks. Its graph
  section is at `.gatehouse.exs:43`.

Cost: one flag and one install section, over the existing graph code.
Escape hatch: a context with a hand-written rank keeps it, and a product
that never runs the flag sees nothing.
