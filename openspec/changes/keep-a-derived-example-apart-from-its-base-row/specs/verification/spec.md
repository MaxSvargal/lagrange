## ADDED Requirements

### Requirement: `verification/FR-1403` - a derived example does not collide with its base's rows

A derived example of `verification/FR-013` and `verification/FR-014` SHALL seed each of its `given` rows with identity values unique to the example, except an identity attribute its derived change sets, so that an identity the resource checks eagerly refuses neither the base nor the example.

#### Scenario: an eager identity does not break a derived example {#verification/FR-1403/S1}
- **GIVEN** a resource with `identity :unique_title, [:title], eager_check?: true` and an update action
- **WHEN** its `generated` and `missing_row` examples run in one test
- **THEN** both pass, and `missing_row` answers `:not_found`

#### Scenario: a derived change keeps the identity value it sets {#verification/FR-1403/S2}
- **GIVEN** a derived example whose change sets the identity attribute
- **WHEN** it runs
- **THEN** its row holds the value the change set
