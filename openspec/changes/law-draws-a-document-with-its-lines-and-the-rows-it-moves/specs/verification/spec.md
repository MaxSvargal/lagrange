## ADDED Requirements

### Requirement: `verification/FR-10454` - a law of a posted document draws its lines and compares the rows it moves

The laws `idempotent` and `inverse` (`testing/FR-1265`) and `commutes` and
`conserves` (`verification/FR-1244`) SHALL draw each row of the resource
with its lines: one to three rows of each `has_many` relationship whose
destination attribute does not admit nil, seeded with the row's key, its
tenant key and its required parents. Each law SHALL compare the rows of the
tenant-scoped resources of the resource's domain, of the resources its
relationships reach, and of the domains or resources its `on:` option
names. The `inverse` law SHALL read its `measure` with the calculations and
aggregates it names loaded through the data layer. A law that declares
`on:` SHALL fail when no draw of its action added, changed or removed a
row of those resources, naming them.

#### Scenario: an engine that posts nothing {#verification/FR-10454/S1}
- **GIVEN** a document with lines whose `post` marks it posted and writes no movement, and `idempotent`, `inverse`, `commutes` and `conserves` declared with `on:` naming the domain of the movements
- **WHEN** each derived property runs
- **THEN** each fails, saying no draw moved a row of that domain

#### Scenario: a repeated post writes its movements again {#verification/FR-10454/S2}
- **GIVEN** a document whose `post` writes one movement per line each time it runs, and `idempotent :post, on: [...]`
- **WHEN** the derived property runs
- **THEN** it fails, printing the drawn document with its lines and the movement the second post added

#### Scenario: an unpost that leaves a movement {#verification/FR-10454/S3}
- **GIVEN** `inverse :unpost, of: :post, measure: expr(moved)`, where `moved` is an aggregate over the document's movements, and an `unpost` that keeps one movement
- **WHEN** the derived property runs
- **THEN** it fails, printing the measure read from the data layer before the post and after the unpost

#### Scenario: a transfer that writes the receipt without the issue {#verification/FR-10454/S4}
- **GIVEN** `conserves :net, over: [:post]`, where `net` sums the document's movements, and a `post` that writes only the receipt of each line
- **WHEN** the derived property runs
- **THEN** it fails naming the measure

#### Scenario: movements of a domain the document reaches {#verification/FR-10454/S5}
- **GIVEN** a document whose `post` writes movements, in another domain reached through its `has_many`, that depend on the order of posting, and `commutes [:post]` without `on:`
- **WHEN** the derived property runs
- **THEN** it fails, naming the movement rows the two orders leave
