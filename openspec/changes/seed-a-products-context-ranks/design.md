## Context

The directive for this change asked for product clusters to be ranked in
the layer gate. The gate already ranks. What is missing is a way to start
using ranks: both products that declare contexts have none, and a fresh
install declares no graph.

Grounding against the code corrected the first draft in four places:

- **The rank check is `rank/2` over `Contexts.upward/2`, not `reverse/2`.**
  `Gatehouse.Graph.reverse/2` filters references by a rank function for
  `Ops.ReferenceLayers`; the context check is the private `rank/2` in
  `Gatehouse.Graph.violations/2`. It flags an edge between two ranked
  contexts of the same layer, a missing layer counting as one layer, when
  the source's rank is at most the target's.
- **The baseline does not exempt a rank finding today.** `--check` fails
  on every finding except `baseline` and `ceiling`, and `rank/2` never
  reads the baseline. FR-997 says the seed writes each breaking edge "into
  the baseline, so that the next `--check` reports no `rank` finding". That
  is only true if the rank check skips an edge the baseline marks, so this
  change adds that one exemption (D3). It corrects the proposal's Non-Goal
  "Changing what `rank` checks": the rule is unchanged, a baseline mark is
  the only new input.
- **`Gatehouse.Graph.Contexts` has no writer.** It reads a declaration
  with `Code.eval_file/1`. Writing ranks back is new code (D4).
- **Install writes no graph and its gates omit the graph step.**
  `Gatehouse.Steps.defaults(:precommit)` is `[:compile, :"deps.unlock",
  :format, :quarantine]`, so a `graph:` section alone would never run in
  the gate. FR-998's `--check` also runs the export rule, which flags any
  module one context names in another unless it is exported.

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
- **D3. A baseline row marked `rank` exempts that edge from the rank
  check.** The mark is the fourth tab-separated column, which
  `Gatehouse.Graph.Baseline.read/1` already accepts and ignores.
  `Baseline` gains a reader for the marked edges, `Graph.config/1` passes
  them under `rank_exempt:`, and `rank/2` skips them. `Baseline.write/2`
  writes the mark back, so `--write-baseline` keeps it on every edge that
  still carries references, and drops it with the row when the edge
  vanishes. Alternative: a separate exemptions file. It would be a second
  list of the same edges that only-falls must keep in step, so it is
  rejected.
- **D4. Write back with the standard library, keeping comments.**
  `--seed-ranks` rewrites the contexts file through
  `Code.string_to_quoted_with_comments/2` and `Code.quoted_to_algebra/2`,
  adding `rank: n` to each unranked context's options, so axonn's header
  comment survives. Alternative: Sourceror or Igniter. Gatehouse lists
  Igniter as optional and has no Sourceror dependency, and
  `mix gatehouse.graph` runs without either, so they are rejected.
- **D5. The baseline absorbs the rest.** With a baseline configured, each
  breaking edge is written or kept at its measured count with the `rank`
  mark; other rows are untouched. With no baseline and at least one
  breaking edge, the seed creates `graph_baseline.tsv` beside the contexts
  file holding every measured context edge, marks the breaking ones, and
  adds `baseline:` to the `graph:` section of `.gatehouse.exs` by the same
  write-back. With no breaking edge and no baseline, it writes no
  baseline. A seeded product then follows the same only-falls rule as an
  adopted one.
- **D6. Install seeds only on a fresh project.** This keeps
  `gatehouse.install`'s rule that an existing `.gatehouse.exs` stays. On a
  fresh one, it writes `graph: [root: "lib/<app>", namespace: <App>,
  contexts: "contexts.exs"]`, writes `contexts.exs` with one context per
  directory under the root, seeded by D1, and lists under each context's
  `exports:` the modules other contexts name today. It adds `:graph` to
  the `precommit` list it writes. A baseline is written only as in D5.
  Without the seeded exports, FR-998/S1's `--check` fails on the export
  rule for any module Sales names under Catalog.
- **reelsberry needs no layer.** It resolves the first open question: the
  rank check treats a missing layer as one layer, so its 3 contexts rank
  among themselves as they are.
- **RESHER's target order is the owner's.** It resolves the second open
  question: the seed records today's order, and the owner writes ranks by
  hand afterwards, which a later seed never changes (FR-997/S3).

## Reuse record

- `Gatehouse.Graph.Contexts.upward/2`: the test of a breaking edge, used by
  both the check and the seed.
- `Gatehouse.Graph.violations/2`: the rank check, with one exemption.
- `Gatehouse.Graph.Tree`: the measured context edges, and the module
  references install turns into exports.
- `Gatehouse.Graph.Baseline` and `mix gatehouse.graph --write-baseline`:
  the row format and writer, extended to keep a mark.
- `Mix.Tasks.Gatehouse.Install`: the fresh-project branch that already
  writes `.gatehouse.exs`.

## Risks / Trade-offs

- **Today's order may be wrong.** A seeded rank can encode a dependency
  that should be reversed. Mitigation: the baseline lists those edges by
  name with the `rank` mark, and the owner fixes ranks by hand.
- **A context with no edges ranks lowest.** That is correct for a leaf, and
  harmless for an unused one.
- **The write-back reformats the file it touches.** `Code.quoted_to_algebra`
  prints with the formatter's defaults, so a hand-aligned contexts file
  changes layout once. Both products already run `mix format` on their
  `.exs` files.

## Open Questions

None. Both draft questions are resolved under Decisions.
