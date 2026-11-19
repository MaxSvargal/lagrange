## ADDED Requirements

### Requirement: `verification/FR-1303` - a product names the implementation files of the rewrite check

`source_rules: [integrity: [code: globs]]` in `.gatehouse.exs` SHALL name the
files whose change makes a changed existing test no rewrite under
`verification/FR-1002`. Without the key the rule SHALL stay a file under a
`lib/` directory, the repository's `.githooks/`, or a `priv/` directory outside
its `test*` and `fixtures` entries. The finding SHALL name the globs it read.

#### Scenario: a tools file counts as code {#verification/FR-1303/S1}
- **GIVEN** `code: ["lib/**", "priv/**", "tools/**"]` and a diff that changes `test/gates/x_test.exs` and `tools/gates/x.ex`
- **WHEN** the check runs as an agent
- **THEN** it reports no rewrite

#### Scenario: the default and the finding text {#verification/FR-1303/S2}
- **GIVEN** no `code:` key and the same diff
- **WHEN** the check runs as an agent
- **THEN** it reports the rewrite and the message names `lib/`, `priv/` and `.githooks/`
