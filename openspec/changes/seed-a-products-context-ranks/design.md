## Context

The directive for this change asked for product clusters to be ranked in
the layer gate. The gate already ranks. What is missing is a way to start
using ranks: both products that declare contexts have none, and a fresh
install declares no graph.

Grounding against the code corrected the first draft in three places:

- **The rank check is `rank/2` over `Contexts.upward/2`, not `reverse/2`.**
  `Gatehouse.Graph.reverse/2` filters references by a rank function for
  `Ops.ReferenceLayers`; the context check is the private `rank/2` in
  `Gatehouse.Graph.violations/2`. It flags an edge between two ranked
  contexts of the same layer, a missing layer counting as one layer, when
  the source's rank is at most the target's.
- **`Gatehouse.Graph.Contexts` has no writer.** It reads a declaration
  with `Code.eval_file/1`, so the seed prints ranks for the owner to paste.
- **Install writes no graph and its gates omit the graph step.**
  `Gatehouse.Steps.defaults(:precommit)` is `[:compile, :"deps.unlock",
  :format, :quarantine]`, so a `graph:` section alone would never run in
  the gate.

## Decisions

- **A cluster is a context with a rank, not a new layer.** Alternative:
  each product cluster as a layer in the product's `layers` file. Layers
  already order whole tiers (library through product). A per-product layer
  would mix two scales in one list, so it is rejected.
- **D1. Seed from a topological order, and collapse cycles.** A pure
  `Gatehouse.Graph.Ranks.seed/2` takes the contexts and the measured
  context edges. Within each layer, the missing layer included, it
  condenses the strongly connected components of the unranked contexts
  into one node each, then ranks each node one above the highest rank it
  names, so a context that names nothing ranks 1. A hand rank is a fixed
  value: it counts as the rank of what names it, and it never changes
  (FR-997/S3). Alternative: alphabetical order with every breaking edge in
  the baseline. That invents an order and makes a long baseline, so it is
  rejected.
- **D2. The seed returns the breaking edges.** After ranking, every edge
  that `Contexts.upward/2` still flags is a breaking edge: an edge inside
  a cycle (FR-997/S2) or an edge into a hand rank at or above its source
  (FR-997/S3).
- **D3. The flag prints and writes nothing.** `--seed-ranks` prints one
  `rank:` line per unranked context and each breaking edge. The owner pastes
  the ranks they accept. A breaking edge stays a `rank` finding until the
  owner reorders or removes it, so pasting a rank never hides a reversed
  dependency. `Contexts.upward/2` already skips an edge with an unranked end,
  so the owner can paste ranks one context at a time.
- **D4. Install writes a bare graph step.** On a fresh project, install
  writes `graph: [root: "lib/<app>", namespace: <App>]` and adds `:graph` to
  the `precommit` list it writes. With no contexts declared, the step checks
  nothing until the owner declares them. An existing `.gatehouse.exs` stays.
- **reelsberry needs no layer.** It resolves the first open question: the
  rank check treats a missing layer as one layer, so its 3 contexts rank
  among themselves as they are.
- **RESHER's target order is the owner's.** It resolves the second open
  question: the seed proposes today's order, and the owner writes ranks by
  hand afterwards, which a later seed never changes (FR-997/S3).
- **Choices made while building.** The seed and the printing live in one
  module, `Gatehouse.Graph.Ranks`: `seed/2` ranks, `report/2` sums the
  measured edges between declared contexts and renders the lines, and the
  task only prints them. Proposed ranks print lowest first, ties by name.
  Contexts of different layers rank apart, each layer from 1.

## Reuse record

- `Gatehouse.Graph.Contexts.upward/2`: the test of a breaking edge, used by
  both the check and the seed.
- `Gatehouse.Graph.violations/2`: the rank check, unchanged.
- `Gatehouse.Graph.edges/2`: the measured context edges.
- `Mix.Tasks.Gatehouse.Install`: the fresh-project branch that already
  writes `.gatehouse.exs`.

## Risks / Trade-offs

- **Today's order may be wrong.** A seeded rank can encode a dependency
  that should be reversed. Mitigation: the owner reads the proposal before
  pasting it, and the breaking edges are printed by name.
- **A context with no edges ranks lowest.** That is correct for a leaf, and
  harmless for an unused one.
- **A project with no `lib/<app>` fails the graph step.** Install names
  `lib/<app>` as the root, and the step raises when that directory is
  missing, as in a bare `mix new` without `--sup`. Phoenix and `--sup`
  projects have it. The raise is guarded by a test, so it stays; the owner
  creates the directory or edits `root:`.

## Deferred

Cut by the owner's simplification review:

- A `rank` mark in the baseline that exempts an edge from the rank check,
  and `--write-baseline` keeping it. `Contexts.upward/2` already skips
  unranked ends (`contexts.ex:37-40`), so ranks can be adopted gradually.
- Writing ranks back into the contexts file with its comments kept.
- Creating a baseline and adding `baseline:` to `.gatehouse.exs`.
- Install seeding a contexts file with `exports:` per directory.

## Open Questions

None. Both draft questions are resolved under Decisions.
