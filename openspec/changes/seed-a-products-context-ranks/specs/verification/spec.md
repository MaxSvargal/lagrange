## ADDED Requirements

Reason (`testing/FR-931`): the rank check exists, but no product can adopt
it without breaking its gate.

### Requirement: `verification/FR-997` — ranks are seeded from today's edges

`mix gatehouse.graph --seed-ranks` SHALL give each context of a layer that
has no `rank:` a rank above every context of the same layer that it names,
with contexts on a cycle sharing one rank. It SHALL NOT change a rank
written by hand. It SHALL write each edge that breaks the resulting order
into the baseline, so that the next `--check` reports no `rank` finding.

#### Scenario: an acyclic graph {#verification/FR-997/S1}
- **WHEN** context `Sales` names `Catalog`, `Catalog` names nothing, and neither has a rank
- **THEN** `Sales` ranks above `Catalog`, and `--check` then reports nothing

#### Scenario: a cycle {#verification/FR-997/S2}
- **WHEN** `Stock` and `Ledgers` name each other
- **THEN** both get one rank, and the baseline holds the edges between them

#### Scenario: a hand-written rank {#verification/FR-997/S3}
- **WHEN** a context already has `rank: 5`
- **THEN** its rank stays 5, and any edge that breaks the order goes to the baseline

### Requirement: `verification/FR-998` — a new product starts with a ranked graph

When no `.gatehouse.exs` exists, `mix gatehouse.install` SHALL write a
`graph:` section naming the product's `lib/<app>` root, its namespace and
a contexts file, with one context per directory under the root, ranked as
in `verification/FR-997`.

#### Scenario: a generated product {#verification/FR-998/S1}
- **WHEN** install runs in a product with `lib/shop/catalog/` and `lib/shop/sales/`, where sales names catalog
- **THEN** the contexts file lists `Catalog` and `Sales`, `Sales` ranks above `Catalog`, and `mix gatehouse.graph --check` passes
