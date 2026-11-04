## ADDED Requirements

### Requirement: `verification/FR-1016` — a standing rule over production code requires an unchanged behaviour

The status check SHALL report a rule in `approval_rules:` whose paths
cover a source directory of the product and whose checks lack
`behaviour: unchanged`, naming the rule. For a rule with that check,
`--check-rule` SHALL record on the base the modules the diff touches in
source directories and compare on the diff (`testing/FR-1004`), and fail
when the comparison fails.

#### Scenario: a rule without the check {#verification/FR-1016/S1}
- **WHEN** `.gatehouse.exs` holds a rule for `lib/**` with no `behaviour: unchanged`
- **THEN** the status check fails naming the rule

#### Scenario: a refactor that changed a result {#verification/FR-1016/S2}
- **GIVEN** a rule for `lib/**` with `behaviour: unchanged` and a diff that changes one function's result
- **WHEN** `--check-rule` runs
- **THEN** it fails naming the function, and the loop parks the change for a person
