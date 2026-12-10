## ADDED Requirements

### Requirement: `verification/FR-9150` - a derived row lands under the parent its input names

When the base example of a non-create action takes a parent's key in its input, the kit SHALL seed the action's row with that parent's key, the same parent the input references, so that a read or update filtered by the key reaches the row.

#### Scenario: a read by parent key finds the seeded row {#verification/FR-9150/S1}
- **GIVEN** a fixture resource `Note` with a required `belongs_to :board` and a read `:for_board` that takes `argument :board_id` and filters `board_id == ^arg(:board_id)`, verified with `outcomes(:for_board, [:ok])` and no companion
- **WHEN** the domain suite runs
- **THEN** `Note.for_board/generated` returns the seeded row, and `Note.for_board/another_tenant` passes, with its control finding that row

### Requirement: `verification/FR-9151` - the kit draws strings a `match:` pattern accepts

The kit SHALL draw a value for a string attribute or argument constrained by `match:` that the pattern accepts, and a unique such value for an identity key, when the pattern uses only literals, character classes and ranges, `.`, groups with alternation, the quantifiers `?`, `*`, `+`, `{n}` and `{n,m}`, and anchors. For a pattern outside that subset, the kit SHALL name the action as unbuildable with the attribute and the construct, and SHALL NOT run it.

#### Scenario: a slug identity is seeded and drawn {#verification/FR-9151/S1}
- **GIVEN** a fixture resource `Page` with an identity on `slug`, constrained by `match: ~r/\A[a-z0-9]+(-[a-z0-9]+)*\z/`, a create `:draft` accepting `slug`, and a read `:read`
- **WHEN** the domain suite runs
- **THEN** `Page.draft/generated` and `Page.read/generated` pass, and no action of `Page` is named as unbuildable

#### Scenario: a pattern outside the subset names its construct {#verification/FR-9151/S2}
- **GIVEN** a fixture create accepting `code` constrained by `match: ~r/\A(a)\1\z/`
- **WHEN** the suite runs
- **THEN** the summary names the action as unbuildable with `code` and `\1`, and no test of it is defined

### Requirement: `verification/FR-9152` - the default examples product builds an operator with its house tenant

`Lagrange.Platform.TestSupport.ExamplesProduct.actor(:operator, tenant)` SHALL return an enabled `Lagrange.Operators.Operator` whose house tenant exists, built by the operators' own create path.

#### Scenario: an operator example runs on the default product {#verification/FR-9152/S1}
- **GIVEN** a verified fixture resource that adopts `Lagrange.Resource.OperatorAccess`, and a companion with `actor(:operator)` reading a seeded row, with no product configured
- **WHEN** the companion runs
- **THEN** the example passes and returns the row
