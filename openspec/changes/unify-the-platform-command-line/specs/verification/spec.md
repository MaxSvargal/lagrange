## ADDED Requirements

### Requirement: `verification/FR-1196` - one namespace per kind of task

A platform Mix task name SHALL follow the table in `design.md`: `gatehouse.*`
for gates and steps, `openspec.*` for changes (approve, show, roadmap,
inbox), `lagrange.loop <verb>` for the loop, `host.*` for the server,
`lagrange.gen.*` for generators, and `<pkg>.install` / `<pkg>.upgrade` only
for an install or upgrade. Levels are separated by a dot and words within a
level by an underscore. `mix gatehouse.openspec.cli_names` SHALL list every
task whose name breaks the table and exit 1 when the list is not empty and
not in the migration list of `design.md`.

#### Scenario: a misplaced name is listed {#verification/FR-1196/S1}
- **GIVEN** a task named `lagrange_gen.gen.page` and a migration list that does not hold it
- **WHEN** `mix gatehouse.openspec.cli_names` runs
- **THEN** it names the task and the expected `lagrange.gen.page` and exits 1

#### Scenario: a listed migration passes {#verification/FR-1196/S2}
- **GIVEN** the same task listed in the migration list with its shim
- **WHEN** the check runs
- **THEN** it exits 0

### Requirement: `verification/FR-1197` - read-only by default, a write is named

A platform task SHALL change nothing by default. It SHALL write only under
`--write`, `--commit` or `--apply`; its `@shortdoc` and its output SHALL name
every git write (commit, branch, worktree) and every remote write it makes.
`--dry-run` SHALL print the plan and run nothing, on the host or off it.
`--check` SHALL read only and exit 1 on drift.

#### Scenario: no flag writes nothing {#verification/FR-1197/S1}
- **GIVEN** a task of the platform run with no write flag in a clean tree
- **WHEN** it finishes
- **THEN** `git status --porcelain` is empty and no remote command ran

#### Scenario: dry-run runs nothing {#verification/FR-1197/S2}
- **GIVEN** `host.converge --dry-run`
- **WHEN** it runs
- **THEN** it prints the playbook command and the hosts, and no `ansible-playbook` process starts

### Requirement: `verification/FR-1198` - one parser for the shared flags and one output shape

`--by person|orchestrator`, `--base REF`, `--host NAME` and `--json` SHALL be
parsed by one module (`Gatehouse.Cli`) used by every platform task, with the
same meaning everywhere. `--by` SHALL refuse any other value. With `--json`
a task SHALL print one JSON object per item on stdout and its human text on
stderr.

#### Scenario: a typo in --by is refused {#verification/FR-1198/S1}
- **GIVEN** any task that takes `--by`
- **WHEN** it runs with `--by orchestratr`
- **THEN** it exits 64 with "--by is person or orchestrator, not orchestratr"

#### Scenario: json goes to stdout only {#verification/FR-1198/S2}
- **GIVEN** a task with two items and `--json`
- **WHEN** stdout and stderr are captured apart
- **THEN** stdout holds two JSON lines and nothing else, and the text is on stderr

### Requirement: `verification/FR-1199` - an unknown flag is refused, the exit codes mean one thing

An unknown flag or subcommand SHALL print usage and exit 64; no task SHALL
drop it silently (`OptionParser.parse!`). Exit codes SHALL be: 0 ok, 1 a
finding or refusal, 10 waits on a person, 12 stuck, 16 deceit, 20 tooling
failure, 64 usage, 75 environment. A task with nothing to do SHALL print
"<task>: nothing to <verb>" and exit 0, and repeating any command SHALL be
safe.

#### Scenario: a misspelt flag stops the command {#verification/FR-1199/S1}
- **GIVEN** `mix host.rollback --hots staging`
- **WHEN** it runs
- **THEN** it prints usage, exits 64 and rolls back no host

#### Scenario: a repeat is a no-op {#verification/FR-1199/S2}
- **GIVEN** a change already approved
- **WHEN** the approve task runs a second time with the same arguments
- **THEN** it prints "approve: nothing to approve" and exits 0

### Requirement: `verification/FR-1200` - single-check tasks become steps, and a rename leaves a shim

The single-check tasks `gatehouse.openspec.bytes`, `ids`, `lock`,
`archive_index` and `registries` SHALL be reachable as `mix gatehouse.step
NAME`, and `gatehouse.passed`, `passed.import` and `passed.record` SHALL be
one task with a subcommand. An old name SHALL stay for one release as a shim
that prints the new name on stderr, does the same work and exits with the
same code. A shim SHALL carry the release it goes in its `@moduledoc`.

#### Scenario: the old name works and says the new {#verification/FR-1200/S1}
- **GIVEN** `mix gatehouse.openspec.bytes` after the fold
- **WHEN** it runs
- **THEN** the work and exit code equal `mix gatehouse.step bytes` and stderr names `gatehouse.step bytes`

#### Scenario: a shim past its release is listed {#verification/FR-1200/S2}
- **GIVEN** a shim whose release is behind the current one
- **WHEN** `mix gatehouse.openspec.cli_names` runs
- **THEN** it lists the shim as due for removal and exits 1

### Requirement: `verification/FR-1201` - one inbox, one metrics report, one roadmap

`lagrange.loop inbox`, `gatehouse.needs_person` and `gatehouse.openspec.person`
SHALL be one report, `mix openspec.inbox`; `gatehouse.metrics`,
`lagrange.loop metrics` and `gatehouse.sessions` SHALL be one
`gatehouse.metrics`; `lagrange.loop roadmap` and `gatehouse.openspec.roadmap`
SHALL be one `openspec.roadmap`. The old names are shims under
`verification/FR-1200`.

#### Scenario: the three inbox names agree {#verification/FR-1201/S1}
- **GIVEN** one change that waits on a person
- **WHEN** `openspec.inbox`, `lagrange.loop inbox` and `gatehouse.needs_person` run
- **THEN** each lists the same row

### Requirement: `verification/FR-1202` - a product alias that shadows the platform is reported

`mix gatehouse.openspec.cli_names` SHALL also read the project's `mix.exs`
and report an alias whose name equals a platform task, current or in the
migration list (for example `openspec.check`), and an alias gate list that differs from the `gates:` of
`.gatehouse.exs`, so `mix precommit` and `mix gatehouse.run precommit` run
the same steps. It SHALL warn, not fail, until the product opts in.

#### Scenario: a shadowing alias is named {#verification/FR-1202/S1}
- **GIVEN** a product alias `openspec.check` and a platform task of that name
- **WHEN** the check runs
- **THEN** it warns with the alias name and the `mix.exs` line

#### Scenario: gate lists that differ are named {#verification/FR-1202/S2}
- **GIVEN** an alias `precommit` with a step that the `precommit` gate lacks
- **WHEN** the check runs
- **THEN** it names the step and the gate

### Requirement: `verification/FR-1203` - a shim or one-off task is removed only when nothing calls it

`gatehouse.openspec.person`, `lagrange.install`, `lagrange_platform.install`,
`host.gateway`, `gatehouse.sobelow.migrate`, `gatehouse.debt.init`,
`lagrange_billing.upgrade` and `lagrange_storage.upgrade` SHALL be removed
only after a search of the platform, the roles, the docs and the products'
`mix.exs` finds no caller. `mix gatehouse.openspec.cli_names --callers NAME`
SHALL print the callers, and the removal task SHALL record the empty result.

#### Scenario: a caller blocks the removal {#verification/FR-1203/S1}
- **GIVEN** a role file that runs `mix host.gateway`
- **WHEN** `cli_names --callers host.gateway` runs
- **THEN** it prints that file and line and exits 1
