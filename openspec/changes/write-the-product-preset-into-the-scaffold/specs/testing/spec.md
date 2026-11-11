## ADDED Requirements

### Requirement: `testing/FR-1185` - a freshly written product passes its own precommit

A product that `lagrange_gen`'s base template, `mix lagrange_gen.install`
or `mix lagrange_kernel.install` has just written SHALL pass its own
`mix precommit` on the first run, with no edit. A preset step that such
a product cannot pass SHALL appear in the written `.gatehouse.exs` under
`skip:` with its reason, and SHALL NOT be dropped silently.

#### Scenario: the starter product's first precommit is green {#testing/FR-1185/S1}
- **GIVEN** the starter product `lagrange_kernel.install` generates against `packages/*`
- **WHEN** `mix precommit` runs in it once, before any edit
- **THEN** it exits 0, and its gate run lists the product preset's steps that are not skipped

#### Scenario: a step the fresh product cannot pass is a named skip {#testing/FR-1185/S2}
- **GIVEN** a written `.gatehouse.exs` whose `skip:` names a preset step
- **WHEN** `mix gatehouse.brief --gates` runs in that product
- **THEN** it prints the skipped step with the reason the writer gave
