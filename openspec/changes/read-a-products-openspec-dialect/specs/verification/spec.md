## ADDED Requirements

Reason (`testing/FR-931`): a second product's tree is misread by four
checks, and three of them pass on it. These requirements let it adopt them.

### Requirement: `verification/FR-999` — a product's OpenSpec dialect is read, not rewritten

The OpenSpec checks SHALL read a requirement id at the start of a
requirement heading's title with or without backticks. They SHALL read
change metadata under the keys the `openspec: [metadata:]` setting maps,
and the test reader SHALL take test keys from the tags `tests: [key_tags:]`
names. With neither setting, they SHALL read as before.

#### Scenario: a bare id is a requirement {#verification/FR-999/S1}
- **WHEN** a spec holds `### Requirement: orders/FR-001 Title` and a second spec claims `orders/FR-001`
- **THEN** `Gatehouse.OpenSpec.Ids` reports the id claimed twice

#### Scenario: a mapped status is read {#verification/FR-999/S2}
- **WHEN** `metadata: [status: "x-status"]` is set and a change's `.openspec.yaml` holds `x-status: draft`
- **THEN** `Gatehouse.OpenSpec.Status` reads the change as `draft`

#### Scenario: a named tag keys a test {#verification/FR-999/S3}
- **WHEN** `key_tags: [:criterion]` is set and a test holds `@tag criterion: "orders/FR-001/S1"`
- **THEN** `ScenarioLinks` counts that scenario as linked

### Requirement: `verification/FR-1000` — the schema link keeps a product's schemas

`mix gatehouse.openspec.schemas` SHALL NOT delete or replace a directory at
`openspec/schemas`. When that path is a directory, it SHALL link each
shipped schema the directory does not hold at `openspec/schemas/<name>`.

#### Scenario: a product schema stays {#verification/FR-1000/S1}
- **WHEN** `openspec/schemas/` is a directory holding a product schema `openspec/schemas/product/`, and `mix gatehouse.openspec.check` runs
- **THEN** `openspec/schemas/product/` is unchanged, the shipped schemas are linked beside it, and the checks run

### Requirement: `verification/FR-1001` — a check that read nothing is not green

A check that read no input from the tree or docs it was configured for
SHALL report `warned`, naming what it read none of. `Gatehouse.DocRules`
SHALL find rule paragraphs by the `docs: [rule_words:]` pattern when set.

#### Scenario: no requirement read {#verification/FR-1001/S1}
- **WHEN** `Gatehouse.OpenSpec.Ids` runs over a tree where it reads no requirement id
- **THEN** the step is `warned` and says it read 0 requirements

#### Scenario: rule words in another language {#verification/FR-1001/S2}
- **WHEN** `rule_words` matches `нельзя` and a configured doc holds a paragraph «Секреты нельзя хранить в репозитории.» with no `(check: ...)`
- **THEN** `DocRules` reports it as a rule paragraph with neither `(check: ...)` nor `(unenforced)`
