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

### Requirement: `platform/FR-275` - the shipped principles template declares the numerals it owns

The principles template that `gatehouse_openspec` ships SHALL hold one
line `Owned numerals: <list>` that lists, in order, the numeral of each
principle heading the template holds and no other. The template SHALL
tell a repository to number its own principles under a numeral the line
does not list or under its own prefix, and to replace an owned numeral
only through a declared override with a reason.

#### Scenario: the line matches the headings {#platform/FR-275/S1}
- **GIVEN** the shipped template
- **WHEN** its `Owned numerals:` line and its `### <numeral>.` headings are read
- **THEN** the line lists exactly the headings' numerals, in heading order

#### Scenario: the numbering rule is stated {#platform/FR-275/S2}
- **GIVEN** the shipped template
- **WHEN** its opening section is read
- **THEN** it names free numerals or an own prefix for a repository's principles and a declared override with a reason for an owned numeral, and no longer lists fixed free numerals
