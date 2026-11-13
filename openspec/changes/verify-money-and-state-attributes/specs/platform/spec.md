## ADDED Requirements

Reason (`agents/FR-262`): a state guard is checked against its transitions, but a resource with no state machine and a closed state list is checked by nothing, and nothing checks the type of a stored amount.

### Requirement: `platform/FR-256` — an amount is not a float, and an integer amount is declared

A resource whose extensions include `Lagrange.Resource.AttributeRules` SHALL fail to compile when it has an attribute of type `:float` or `Ash.Type.Float`, or an `:integer` attribute whose name ends in one of `amount_suffixes`, unless `allow_integer` names that attribute with a non-blank reason. The failure SHALL name the resource, the attribute and the fix.

#### Scenario: a float amount {#platform/FR-256/S1}
- **GIVEN** a resource with `attribute :total, :float`
- **WHEN** it is compiled
- **THEN** the build fails naming the resource and `:total`

#### Scenario: an undeclared integer amount {#platform/FR-256/S2}
- **GIVEN** a resource with `attribute :net_amount, :integer` and no `allow_integer`
- **WHEN** it is compiled
- **THEN** the build fails and names a listed money type and `:decimal` as the fixes

#### Scenario: a declared integer and a blank reason {#platform/FR-256/S3}
- **GIVEN** `allow_integer :net_amount, "minor units"` in one resource and `allow_integer :net_amount, " "` in another
- **WHEN** both are compiled
- **THEN** the first compiles and the second fails naming the missing reason

### Requirement: `platform/FR-257` — a state attribute needs a state machine

A resource whose extensions include `Lagrange.Resource.AttributeRules` SHALL fail to compile when it has an attribute named `state` or `status` with a closed `one_of` list and no state machine, unless `allow_state` names the attribute with a non-blank reason.

#### Scenario: a state with no machine {#platform/FR-257/S1}
- **GIVEN** a resource with `attribute :status, :atom, constraints: [one_of: [:open, :closed]]` and no state machine
- **WHEN** it is compiled
- **THEN** the build fails naming the resource and `:status`

#### Scenario: a state with a machine, and free text {#platform/FR-257/S2}
- **GIVEN** one resource with the same attribute and a state machine, and another whose `status` is a string with no `one_of`
- **WHEN** both are compiled
- **THEN** both compile
