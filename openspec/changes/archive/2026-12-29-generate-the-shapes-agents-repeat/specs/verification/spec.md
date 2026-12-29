## ADDED Requirements

### Requirement: `verification/FR-9102` - five generators write the shapes agents repeat

`mix lagrange.gen.change`, `lagrange.gen.source_rule`, `lagrange.gen.steward_rule`, `lagrange.gen.loop_host_task` and `lagrange.gen.gate_entry` SHALL each write the new files of their shape, with every id drawn from the repository's id counter, and a test whose body fails until it is written. Each SHALL print the list of what is left to write.

#### Scenario: a change skeleton holds every artifact {#verification/FR-9102/S1}
- **GIVEN** a name and two requirements
- **WHEN** `lagrange.gen.change` runs
- **THEN** the change holds metadata, proposal, design with an Evidence section, tasks, a delta spec, a contract keyed to both ids and a failing test

#### Scenario: each other shape writes its files and a failing test {#verification/FR-9102/S2}
- **GIVEN** a name for a source rule, a steward rule, a loop host task and a gate entry
- **WHEN** each generator runs
- **THEN** each writes its files, one test fails with "body not written", and the left-to-write list is not empty

### Requirement: `verification/FR-9103` - a generator never overwrites and checks the name first

A generator SHALL refuse when any file it would write exists, naming the file, and SHALL write nothing then. It SHALL refuse a name that is not letters, digits, dashes, underscores or spaces, and an unknown shape.

#### Scenario: an existing file stops the run {#verification/FR-9103/S1}
- **GIVEN** the source rule file of the name already exists
- **WHEN** `lagrange.gen.source_rule` runs with that name
- **THEN** it fails naming the file, the file is unchanged and its test file is not written

#### Scenario: a bad name or shape is refused {#verification/FR-9103/S2}
- **WHEN** a generator runs with the name `../escape` or an unknown shape
- **THEN** it fails and writes nothing

### Requirement: `verification/FR-9104` - a named change gets the requirement

With `--change NAME` a generator SHALL append its requirement to `openspec/changes/NAME/specs/CAPABILITY/spec.md`, creating the file under an `## ADDED Requirements` heading when absent.

#### Scenario: two generators share one delta spec {#verification/FR-9104/S1}
- **WHEN** two generators of the same capability run with the same `--change`
- **THEN** the spec holds one heading and both requirements

### Requirement: `verification/FR-9105` - ids come from the counter and the task reports

Without a test override a generator SHALL reserve its ids with the repository's id counter. The mix task SHALL print the ids, each written file and what is left to write, and fail with usage when no name is given.

#### Scenario: ids are reserved in order {#verification/FR-9105/S1}
- **GIVEN** a capability whose highest id is 40
- **WHEN** ids are drawn twice
- **THEN** the draws are 41 and 42, then 43

#### Scenario: the task prints its report {#verification/FR-9105/S2}
- **WHEN** `mix lagrange.gen.change print-me` runs
- **THEN** it prints `ids:`, one `wrote` line per file and `left to write:`
