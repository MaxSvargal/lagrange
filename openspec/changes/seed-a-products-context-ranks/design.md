## Context

The directive for this change asked for product clusters to be ranked in
the layer gate. The gate already ranks. What is missing is a way to start
using ranks: both products that declare contexts have none, and a fresh
install declares no graph.

## Decisions

- **A cluster is a context with a rank, not a new layer.** Alternative:
  each product cluster as a layer in the product's `layers` file. Layers
  already order whole tiers (library through product). A per-product layer
  would mix two scales in one list, so it is rejected.
- **Seed from a topological order, and collapse cycles.** Condense
  strongly connected components into one node each, then rank by longest
  path from the sinks. Alternative: alphabetical order with every breaking
  edge in the baseline. That invents an order and makes a long baseline,
  so it is rejected.
- **The baseline absorbs the rest.** It reuses `--write-baseline`'s writer,
  so a seeded product follows the same only-falls rule as an adopted one.
- **Install seeds only on a fresh project.** This keeps
  `gatehouse.install`'s rule that an existing `.gatehouse.exs` stays.

## Reuse record

- `Gatehouse.Graph.violations/2` and `reverse/2` (`graph.ex:49`): the rank
  check and the reverse-edge set that the seed must empty.
- `Gatehouse.Graph.Contexts`: the declaration format, and writing back
  `{name, opts}` pairs.
- `mix gatehouse.graph --write-baseline`: the baseline writer.
- `Mix.Tasks.Gatehouse.Install`: the fresh-project branch that already
  writes `.gatehouse.exs`.

## Risks / Trade-offs

- **Today's order may be wrong.** A seeded rank can encode a dependency
  that should be reversed. Mitigation: the baseline lists those edges by
  name, and the owner fixes ranks by hand.
- **A context with no edges ranks lowest.** That is correct for a leaf, and
  harmless for an unused one.

## Open Questions

- Should the seed also give reelsberry's contexts a layer, or is one
  implicit layer enough for a product with three contexts?
- Should RESHER's target cluster order, from its own architecture docs, be
  written by hand instead of seeded, once it runs on Lagrange?
