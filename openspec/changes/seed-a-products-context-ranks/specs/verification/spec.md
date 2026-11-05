## ADDED Requirements

Reason (`testing/FR-931`): the rank check exists, but no product can adopt
it without first inventing an order by hand.

### Requirement: `verification/FR-997` — ranks are proposed from today's edges

`mix gatehouse.graph --seed-ranks` SHALL print, for each context of a layer
that has no `rank:`, a rank above every context of the same layer that it
names, with contexts on a cycle sharing one rank. It SHALL NOT propose a
change to a rank written by hand. It SHALL print each edge that breaks the
proposed order, and SHALL write no file.

#### Scenario: an acyclic graph {#verification/FR-997/S1}
- **WHEN** context `Sales` names `Catalog`, `Catalog` names nothing, and neither has a rank
- **THEN** `Sales` is proposed a rank above `Catalog`, and no edge is printed as breaking

#### Scenario: a cycle {#verification/FR-997/S2}
- **WHEN** `Stock` and `Ledgers` name each other
- **THEN** both are proposed one rank, and the edges between them are printed as breaking

#### Scenario: a hand-written rank {#verification/FR-997/S3}
- **WHEN** a context already has `rank: 5`
- **THEN** its rank stays 5, and any edge that breaks the order is printed as breaking

### Requirement: `verification/FR-998` — a new product starts with a graph step

When no `.gatehouse.exs` exists, `mix gatehouse.install` SHALL write a
`graph:` section naming the product's `lib/<app>` root and its namespace,
and SHALL list `:graph` in the `precommit` steps it writes.

#### Scenario: a generated product {#verification/FR-998/S1}
- **WHEN** install runs in a product named `shop` with no `.gatehouse.exs`
- **THEN** `.gatehouse.exs` holds `graph: [root: "lib/shop", namespace: Shop]`, and its `precommit` steps include `:graph`
