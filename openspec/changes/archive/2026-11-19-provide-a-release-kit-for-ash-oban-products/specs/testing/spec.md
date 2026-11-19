## ADDED Requirements

### Requirement: `testing/FR-1286` - a gate defined as a mix alias records its pass or the check names the missing step

For each gate that the trunk pre-push hook reads with `mix gatehouse.passed GATE`, `mix gatehouse.alias.check` SHALL resolve the gate's mix alias in the product's `mix.exs`. When the gate is an alias list whose last element is not `gatehouse.passed.record GATE`, or is a single string or function, the check SHALL fail naming the product, the alias, the gate and the line to add. A gate that Gatehouse runs itself is out of scope. `mix precommit` of a product SHALL run the check as a step, and the pre-push hook's refusal for a gate with no record SHALL name the same missing step.

#### Scenario: a prepush alias without the record step fails {#testing/FR-1286/S1}
- **GIVEN** a fixture product whose `prepush` alias is `["test", "format --check-formatted"]`
- **WHEN** `mix gatehouse.alias.check` runs
- **THEN** it exits 1 and its text names `prepush` and `gatehouse.passed.record prepush`

#### Scenario: an alias that ends with the record passes {#testing/FR-1286/S2}
- **GIVEN** the same alias ending with `"gatehouse.passed.record prepush"`
- **WHEN** the check runs
- **THEN** it exits 0

#### Scenario: a record in the middle fails {#testing/FR-1286/S3}
- **GIVEN** an alias with `gatehouse.passed.record prepush` followed by another step
- **WHEN** the check runs
- **THEN** it exits 1, because a step after the record can still fail a tree the record called green

#### Scenario: the hook names the cause {#testing/FR-1286/S4}
- **GIVEN** a push to `main` whose head has no recorded `prepush` pass in a product with an alias gate
- **WHEN** the pre-push hook runs
- **THEN** its refusal names the alias gate and the `gatehouse.passed.record` step, not only the missing file
