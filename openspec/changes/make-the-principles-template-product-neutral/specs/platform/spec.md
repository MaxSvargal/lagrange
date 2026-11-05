## ADDED Requirements

### Requirement: `platform/FR-215` - the shipped principles template is product-neutral

The principles template that `gatehouse_openspec` ships SHALL name no
product or product harness, and SHALL name only `mix` tasks that ship
with Lagrange, come from Ash, or are the product conventions
`precommit` and `prepush`.

#### Scenario: no product is named {#platform/FR-215/S1}
- **WHEN** the shipped template is read
- **THEN** it names none of Axonn, RESHER, Reelsberry and pawl

#### Scenario: only shipped tasks are named {#platform/FR-215/S2}
- **WHEN** the shipped template names `mix` tasks
- **THEN** each is one of `precommit`, `prepush`, `openspec.check`, `ash.codegen` and `gatehouse.mutate`
