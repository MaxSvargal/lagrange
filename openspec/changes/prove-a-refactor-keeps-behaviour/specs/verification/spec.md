## ADDED Requirements

### Requirement: `verification/FR-1023` — a standing rule over production code requires an unchanged behaviour

The status check SHALL report a rule in `approval_rules:` whose paths
match a file under `mutation: [sources:]` and whose `checks` lack
`behaviour`, naming the rule. For a rule with `behaviour`,
`mix gatehouse.openspec.rule check` (`verification/FR-1021`) SHALL run
`mix gatehouse.behaviour --base REF` (`testing/FR-1017`) and fail when it
fails.

#### Scenario: a rule without the check {#verification/FR-1023/S1}
- **WHEN** `.gatehouse.exs` holds a rule for `lib/**` with no `behaviour` check
- **THEN** the status check fails naming the rule, and a rule for `test/**` without it passes

#### Scenario: a refactor that changed a result {#verification/FR-1023/S2}
- **GIVEN** a rule for `lib/**` with `checks: [:behaviour]` and a diff that changes one function's result
- **WHEN** the rule check runs
- **THEN** it fails naming the function
