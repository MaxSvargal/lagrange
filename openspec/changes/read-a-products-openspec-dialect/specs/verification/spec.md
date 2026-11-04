## ADDED Requirements

Reason (`testing/FR-931`): a second product's tree is misread by four
checks, and three of them pass on it. These requirements let it adopt them.

### Requirement: `verification/FR-999` — a product's OpenSpec dialect is read as written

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

### Requirement: `verification/FR-1017` — change metadata is written in the product's dialect

`Gatehouse.OpenSpec.Metadata` SHALL read a change's `.openspec.yaml` with
a YAML parser and return each key under the platform's name, mapped back
through `openspec: [metadata:]`, including `depends_on` as a list. Setting
one key SHALL write it under the product's name and leave every other line
of the file byte for byte unchanged. `openspec: [proposed_contract:]`
SHALL name the path, relative to a change folder, where a draft keeps its
contract before approval; unset, a draft has none.

#### Scenario: a mapped key written {#verification/FR-1017/S1}
- **GIVEN** `metadata: [status: "x-status"]` and a file holding a comment line, `x-status: draft` and `x-depends-on: ["12"]`
- **WHEN** the status is set to approved
- **THEN** the file holds `x-status: approved`, the comment and `x-depends-on` line are unchanged, and no `status:` key was added

#### Scenario: a list read {#verification/FR-1017/S2}
- **WHEN** a file holds `depends_on:` as a block list over two lines
- **THEN** the reader returns both names
