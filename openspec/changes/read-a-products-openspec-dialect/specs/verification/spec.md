## ADDED Requirements

Reason (`testing/FR-931`): a second product's tree is misread by four
checks, and three of them pass on it. These requirements let it adopt them
once it renames its change metadata keys.

### Requirement: `verification/FR-999` — a product's requirement ids and test tags are read as written

The OpenSpec checks SHALL read a requirement id at the start of a
requirement heading's title with or without backticks, and the test reader
SHALL take test keys from the tags `tests: [key_tags:]` names. Without the
setting, the test reader SHALL read as before.

#### Scenario: a bare id is a requirement {#verification/FR-999/S1}
- **WHEN** a spec holds `### Requirement: orders/FR-001 Title` and a second spec claims `orders/FR-001`
- **THEN** `Gatehouse.OpenSpec.Ids` reports the id claimed twice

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
- **WHEN** `rule_words` matches a non-English word for "must not" (the Russian word, written in Cyrillic in the doc) and a configured doc holds a paragraph in that language using it, with no `(check: ...)`
- **THEN** `DocRules` reports it as a rule paragraph with neither `(check: ...)` nor `(unenforced)`

### Requirement: `verification/FR-1024` — change metadata is read with a YAML parser and written one key in place

`Gatehouse.OpenSpec.Metadata` SHALL read a change's `.openspec.yaml` with
a YAML parser and return each key, including `depends_on` as a list.
Setting one key SHALL write that key and leave every other line of the
file byte for byte unchanged. `openspec: [proposed_contract:]`
SHALL name the path, relative to a change folder, where a draft keeps its
contract before approval; unset, a draft has none.

#### Scenario: one key written in place {#verification/FR-1024/S1}
- **GIVEN** a file holding a comment line, `status: draft` and `depends_on: ["12"]`
- **WHEN** the status is set to approved
- **THEN** the file holds `status: approved`, and the comment and `depends_on` line are unchanged

#### Scenario: a list read {#verification/FR-1024/S2}
- **WHEN** a file holds `depends_on:` as a block list over two lines
- **THEN** the reader returns both names
