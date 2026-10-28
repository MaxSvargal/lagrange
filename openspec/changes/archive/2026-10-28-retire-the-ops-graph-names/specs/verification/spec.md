## MODIFIED Requirements

### Requirement: `verification/FR-050` — a ceiling or baseline merges by row key

Every `*.ceiling` file, every `ops/baselines/*.tsv` and
`openspec/specs/obligations.lock` SHALL be merged by the `bookkeeping`
merge driver (`ops/scripts/bookkeeping_merge.exs`) as a map from row key to
value. A row changed on
one side only SHALL take that side's value; a row added on one side SHALL
be kept; a row removed on one side and unchanged on the other SHALL be
removed. A row changed on both sides SHALL take the value the file's rule
prescribes:

- for a count (every row of a `:scalar` ceiling, and every row of a `test.ceiling` except `wall`): each numeric field as ours + theirs − base, where base is 0 when the base lacks the row, floored at 0;
- for any other ceiling numeric field: the lower value;
- for a baseline or a lock row: a conflict.

A lock row's key SHALL be its requirement or scenario id. Comment lines
changed on both sides SHALL keep both
sides' lines. The merged file SHALL keep the current branch's row order,
sorted by key when both sides are, and SHALL contain no conflict marker
unless a row could not be settled, in which
case that row alone SHALL carry the standard markers and the driver SHALL
exit non-zero.

#### Scenario: two raises of different rows merge cleanly {#verification/FR-050/S1}
- **WHEN** one side raises the row for file A and the other the row for file B in `studio-surface.ceiling`
- **THEN** the merge succeeds and the result holds both raised rows

#### Scenario: both sides change one ceiling row {#verification/FR-050/S2}
- **WHEN** both sides change the same `studio-surface.ceiling` row to different values
- **THEN** the merge succeeds with the lower value of each field

#### Scenario: both sides change one baseline row {#verification/FR-050/S3}
- **WHEN** both sides change the same `compile_connected.tsv` row to different values
- **THEN** the driver exits non-zero and only that row carries conflict markers

#### Scenario: both sides change one count {#verification/FR-050/S4}
- **WHEN** `test.ceiling` has `hand_written 583` at the base, ours lowers it to `582` and theirs raises it to `584`
- **THEN** the merge succeeds with `hand_written 583`, and a `wall` row changed on both sides takes the lower value

#### Scenario: neighbouring lock rows merge cleanly {#verification/FR-050/S5}
- **WHEN** one side adds `billing/FR-010` with its scenario rows and the other changes the digest of `billing/FR-011` in `obligations.lock`
- **THEN** the merge succeeds holding both, and a digest changed on both sides conflicts alone naming `mix gatehouse.openspec.lock --write`

### Requirement: `verification/FR-067` — the layer and context-graph engine is `Gatehouse.Graph`

The layer map, context ranks and exports, module-reference measurement,
edge baseline and migration parser SHALL live in `packages/gatehouse` as
`Gatehouse.Graph`, which SHALL name no `Ash`, `Spark` or `Foundry` module.
`Gatehouse.Graph.violations/2` SHALL be public and pure: given edges and a
graph config, it SHALL return `Gatehouse.Finding` structs without reading
files. Edge sources beyond the AST SHALL plug in through
`Gatehouse.Graph.Source`, listed under `graph:` in `.gatehouse.exs`.
`graph: [root:]` SHALL measure a product's tree, one context per
directory, and `mix gatehouse.graph --check` SHALL fail when product code
names a framework module that no resolved dependency's `api.snapshot`
lists. Lagrange's ops suite SHALL measure its own packages through
`Gatehouse.Graph.measure/2`.

#### Scenario: the engine names no framework {#verification/FR-067/S1}
- **WHEN** every file under `packages/gatehouse/lib/gatehouse/graph` and `packages/gatehouse/lib/gatehouse/graph.ex` is read
- **THEN** none names `Ash`, `Spark` or `Foundry`

#### Scenario: a rank violation is found from given edges {#verification/FR-067/S2}
- **WHEN** `Gatehouse.Graph.violations/2` is called with one edge from context `Shop.Orders` (rank 1) to `Shop.Basket` (rank 2) of one layer, and one edge back
- **THEN** one finding names the edge `Shop.Orders -> Shop.Basket` and none names `Shop.Basket -> Shop.Orders`

#### Scenario: Axonn configures the engine {#verification/FR-067/S3}
- **WHEN** Axonn's `.gatehouse.exs` is read
- **THEN** `graph:` names a `root:`, a `namespace:` and a `contexts:` file, and `mix gatehouse.graph --check` fails on a framework module no `api.snapshot` lists
