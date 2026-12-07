## ADDED Requirements

### Requirement: `verification/FR-9134` - a refusal names the person's command

Every `fix:` text of a `Gatehouse.Steps` step and every row of
`priv/refusal_fixes.tsv` that names a person SHALL also name, in
backticks, a `mix` command that carries that person's act.

#### Scenario: every person-deferring fix names a command {#verification/FR-9134/S1}
- **GIVEN** every step of `Gatehouse.Steps` and every row of the refusal table
- **WHEN** a fix text holds the word "person"
- **THEN** it holds a backticked command starting with `mix `

#### Scenario: test_integrity names the instruct task {#verification/FR-9134/S2}
- **GIVEN** a branch that deletes an assertion from a test file without changing its code
- **WHEN** `test_integrity` reports it
- **THEN** the finding names `mix gatehouse.instruct`

### Requirement: `verification/FR-9135` - the instruct task records a person's word

`mix gatehouse.instruct --covers GLOBS --words TEXT` SHALL commit the
index on `HEAD`, through git with no hook and empty when nothing is
staged, carrying `Approved-By: person`, `Approval-Rule: instruction`,
`Person:` the git author, `Instruction:` the words and `Covers:` the
globs, which `Gatehouse.Base.instruction/3` and
`Gatehouse.Ceilings.by_person/3` read. It SHALL refuse when
`GATEHOUSE_ACTOR` is `agent` or `runner`, when the author is not in
`persons:`, or when `--covers` or `--words` is empty.

#### Scenario: the commit is read as an instruction {#verification/FR-9135/S1}
- **GIVEN** a repository and the task run with `--covers test/a_test.exs --words "move it"`
- **WHEN** `Gatehouse.Base.instruction/3` reads `test/a_test.exs`
- **THEN** it returns the new commit, the author and "move it", and a staged file is in that commit

#### Scenario: an agent actor is refused {#verification/FR-9135/S2}
- **GIVEN** `GATEHOUSE_ACTOR=agent`
- **WHEN** the task runs
- **THEN** it exits non-zero and `HEAD` is unchanged

#### Scenario: empty words or an unlisted author are refused {#verification/FR-9135/S3}
- **GIVEN** `--words ""`, or an author not in `persons:`
- **WHEN** the task runs
- **THEN** it exits non-zero naming the cause and `HEAD` is unchanged

### Requirement: `verification/FR-9136` - the platform paths document

`docs/agents/platform-paths.md` SHALL list each act an agent performs in a
person's name only on their explicit word, each with its `mix` command,
and every command it names SHALL be a task the project defines.

#### Scenario: every named task exists {#verification/FR-9136/S1}
- **GIVEN** `docs/agents/platform-paths.md`
- **WHEN** each backticked `mix` task in it is looked up
- **THEN** a package under `packages/` defines its `Mix.Tasks` module
