## ADDED Requirements

### Requirement: `platform/FR-221` - each package declares the tasks it owns

Every package with a `lib/` SHALL hold, in its `usage-rules.md`, a
`## Tasks` section with a table whose columns are `Use when`, `Run` and
`Hand-rolled as`, and at least one row. `Use when` SHALL hold one or
more phrases separated by `;`. `Run` SHALL hold one or more backticked
commands or entry points. `Hand-rolled as` SHALL hold backticked
literal tokens, or `-` when nothing outside the package replaces the
row. The `package_tasks` source rule SHALL fail, naming the package and
the row, on a package with no table, a row with an empty cell, a `mix`
command in `Run` that no Mix task of the tree defines, and a Mix task
of the package with a `@shortdoc` that no row's `Run` names.

#### Scenario: a package with no table {#platform/FR-221/S1}
- **GIVEN** a fixture tree whose `packages/a/` has a `lib/` and a `usage-rules.md` without a `## Tasks` section
- **WHEN** the `package_tasks` rule runs
- **THEN** it fails naming `packages/a` and the three column names

#### Scenario: a public task no row names {#platform/FR-221/S2}
- **GIVEN** a fixture package whose `lib/mix/tasks/a.upgrade.ex` has a `@shortdoc`, and whose table names only `mix a.converge`
- **WHEN** the `package_tasks` rule runs
- **THEN** it fails naming `mix a.upgrade`, and passes once a row's `Run` names it

#### Scenario: a row naming a task that does not exist {#platform/FR-221/S3}
- **GIVEN** a fixture table row whose `Run` is `` `mix a.provision` `` and no Mix task `a.provision` in the tree
- **WHEN** the `package_tasks` rule runs
- **THEN** it fails naming the row and `mix a.provision`

### Requirement: `platform/FR-222` - one routing table, and one skill generated from it

`mix gatehouse.brief --tasks` SHALL print one row per declared task of
every package the project resolves, from the `## Tasks` tables of the
root's `packages/*/usage-rules.md` and of each dependency's
`usage-rules.md`, with the package, the phrases, the command and the
tokens. With a phrase argument it SHALL print only the rows that share
at least one word of four or more letters with it, outside a fixed
stop list, ordered by the number of shared words and then by package
name, or one line saying no row matches. `--write` SHALL generate the skill named by
`tasks: [skill:]` in `.gatehouse.exs`: a `SKILL.md` whose description
is a fixed lead followed by the `Use when` phrases of the rows whose
`Run` holds a `mix` command, at most 1024 bytes, and whose body is the
table; and `references/bypass.tsv`, one line per token with its
package and command. The `task_routing` step of `precommit` SHALL fail
when `--write` would change either file, or when the description would
exceed 1024 bytes, naming the packages with the most phrase bytes. The
`lagrange-orchestrator` and `lagrange-lane-protocol` skills SHALL tell
the agent to run `mix gatehouse.brief --tasks` with what it needs
before it writes a script or a module that stands in for a platform
command or seam.

#### Scenario: a phrase finds its command {#platform/FR-222/S1}
- **GIVEN** a fixture tree whose `packages/host/usage-rules.md` routes "set up a server; provision a host" to `` `mix host.converge` ``
- **WHEN** `mix gatehouse.brief --tasks "set up a dev server for loops"` runs
- **THEN** the first row printed is `mix host.converge` with its package, and a phrase sharing no word prints the no-match line

#### Scenario: the skill lags the tables {#platform/FR-222/S2}
- **GIVEN** a fixture tree with a generated `lagrange-tasks` skill, and a row then added to one package's table
- **WHEN** the `task_routing` step runs
- **THEN** it fails naming `mix gatehouse.brief --tasks --write`, and passes after that command runs

#### Scenario: the description stays within the limit {#platform/FR-222/S3}
- **GIVEN** fixture tables whose `mix` rows' phrases total more than 1024 bytes with the lead
- **WHEN** the `task_routing` step runs
- **THEN** it fails naming the package with the most phrase bytes first

#### Scenario: the loop skills consult the table {#platform/FR-222/S4}
- **GIVEN** the shipped `lagrange-orchestrator` and `lagrange-lane-protocol` `SKILL.md` files
- **WHEN** the plugin test reads them
- **THEN** each names `mix gatehouse.brief --tasks` in a sentence that also names a script

### Requirement: `platform/FR-223` - the routing ships graded prompts

The generated `lagrange-tasks` skill SHALL hold `evals/evals.json` in
the shape of `verification/FR-1061`, with at least eight prompts, each
naming its expected command in `expected_command`, and at least one
prompt whose `expected_command` is `none`. The plugin test SHALL rank
each prompt with the ranking of `platform/FR-222` and SHALL fail,
naming the prompt, when the expected command is not in the first row,
or when a `none` prompt ranks any row. The live tier of
`verification/FR-1061` SHALL run these prompts in a fixture product
that loads the plugin and not Lagrange's `CLAUDE.md`, with one
expectation per prompt that the session names or runs the expected
command and writes no file holding a token of that row.

#### Scenario: a prompt the table misroutes {#platform/FR-223/S1}
- **GIVEN** the shipped evals and a copy of the tables with the `mix host.pg_upgrade` row removed
- **WHEN** the plugin test ranks the prompts
- **THEN** it fails naming the PostgreSQL upgrade prompt and `mix host.pg_upgrade`

#### Scenario: a prompt the platform does not cover {#platform/FR-223/S2}
- **GIVEN** an eval prompt with `expected_command: none` and a fixture row whose phrases share a word with it
- **WHEN** the plugin test ranks the prompts
- **THEN** it fails naming that prompt and the row that matched
