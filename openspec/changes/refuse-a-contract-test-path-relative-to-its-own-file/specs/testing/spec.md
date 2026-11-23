## ADDED Requirements

### Requirement: `testing/FR-1507` - a contract test takes no path by climbing from its own file

`mix gatehouse.openspec.check` SHALL report a finding for each line of a
`.exs` file under an open change's `contract/` directory that, outside a
comment, builds a path from `__DIR__` or `__ENV__.file` with a `..` segment,
naming the file and line. A line listed as `path:line` in
`openspec: [tolerated_contract_paths:]` SHALL NOT be reported, and an entry
whose line holds no such path SHALL itself be a finding.

#### Scenario: a climb is reported and a root path is not {#testing/FR-1507/S1}
- **GIVEN** an open change whose `contract/a_test.exs` reads `Path.expand("../../fixtures/x", __DIR__)` on line 4 and `Path.join(File.cwd!(), "priv/x")` on line 5
- **WHEN** `mix gatehouse.openspec.check` runs
- **THEN** it reports `contract/a_test.exs:4` and not line 5

#### Scenario: the tolerated list only shrinks {#testing/FR-1507/S2}
- **GIVEN** `tolerated_contract_paths:` naming the finding of S1 and a second entry for a line that no longer climbs
- **WHEN** the check runs
- **THEN** it reports only the stale second entry
