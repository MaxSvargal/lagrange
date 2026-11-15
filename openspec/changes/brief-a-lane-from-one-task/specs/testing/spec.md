## ADDED Requirements

### Requirement: `testing/FR-1287` - a task's brief prints only what the task cites and touches

`mix gatehouse.brief --task <change> <task-id>` SHALL print, in this
order, the task's line with its indented lines; each requirement the
task cites, with its statement and the scenarios the task cites, or
every scenario when it cites the requirement alone, taken from the
change's delta when the delta holds it and from the living spec
otherwise; each design decision of the change the task cites; the
contract entry, as written, of each resource the task names by module
or by source path; the `precommit` steps whose scope covers the paths
the task names, each with its fix; the read-only paths, being the
`readonly:` globs and the change's own contract; and the command that
commits the task. A cited id or decision that resolves nowhere, or a
bare id more than one of the change's capabilities holds, SHALL be
listed as unresolved and SHALL NOT change the exit code. The brief
SHALL print no other task, requirement, decision or contract entry of
the change. An unknown change or task id SHALL exit non-zero naming
the open changes or the change's task ids.

#### Scenario: one task's slice {#testing/FR-1287/S1}
- **GIVEN** a fixture change with tasks 1.1 and 1.2, two requirements, design decisions D1 and D2 and two contract resources, where task 1.2 cites the second requirement's S2, D2 and the module of the second resource, and names one file under a declared context
- **WHEN** `mix gatehouse.brief --task fixture 1.2` runs
- **THEN** it prints task 1.2's text, the second requirement's statement and S2 only, D2, the second resource's contract entry, the `precommit` steps on that file and the task commit command, and none of task 1.1, the first requirement, the second requirement's other scenarios, D1 or the first resource

#### Scenario: a requirement cited alone, from the delta first {#testing/FR-1287/S2}
- **GIVEN** the fixture change's delta modifies a requirement the living spec also holds, and a task cites it with no scenario
- **WHEN** the brief of that task runs
- **THEN** it prints the delta's text of that requirement with all its scenarios, and not the living spec's text

#### Scenario: an unresolved citation is listed {#testing/FR-1287/S3}
- **GIVEN** a task that cites `testing/FR-9999` and D7, neither of which exists, and a bare `FR-004` two of the change's capabilities hold
- **WHEN** the brief of that task runs
- **THEN** it exits 0 and lists all three as unresolved, the bare id with both candidate capabilities

#### Scenario: an unknown task {#testing/FR-1287/S4}
- **WHEN** `mix gatehouse.brief --task fixture 9.9` runs
- **THEN** it exits non-zero and names the fixture change's task ids

### Requirement: `testing/FR-1288` - a task's brief is deterministic and local

The task brief SHALL be a function of the files it reads: the same tree
SHALL give byte-identical text and byte-identical `--json` output, from
any working directory inside the repository, with no time, absolute
path, host or git state in it. An edit to a task, requirement, scenario,
design decision or contract entry the task does not cite or name SHALL
leave its brief byte-identical. Sections SHALL keep the order of
`testing/FR-1287`, and the items in each SHALL follow the order of
their first mention in the task's text.

#### Scenario: two runs, one output {#testing/FR-1288/S1}
- **WHEN** the brief of the fixture's task 1.2 runs twice, once from the repository root and once from a package directory, each with and without `--json`
- **THEN** the two text outputs are byte-identical, the two JSON outputs are byte-identical, and neither contains the fixture's absolute path

#### Scenario: an edit elsewhere changes nothing {#testing/FR-1288/S2}
- **GIVEN** the brief of the fixture's task 1.2
- **WHEN** task 1.1's text, the first requirement, D1 and the first resource's contract entry are each edited and the brief runs again
- **THEN** its output is byte-identical to the first

#### Scenario: an edit to a cited section shows {#testing/FR-1288/S3}
- **GIVEN** the brief of the fixture's task 1.2
- **WHEN** the text of S2 of the second requirement is edited and the brief runs again
- **THEN** the output differs exactly in that scenario's lines
