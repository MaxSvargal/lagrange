## ADDED Requirements

### Requirement: `verification/FR-9144` - a task's tier is a marker the settings name

`openspec: [tiers:]` SHALL list the tier names a task may carry, default `[:gate, :mechanical, :standard, :deep]`, and a product's `.gatehouse.exs` SHALL be able to replace the list. `mix openspec.check` SHALL report each open task line whose `{tier: NAME}` names a tier the list does not hold, naming the change, the task and the allowed names. `Gatehouse.OpenSpec.Ready` SHALL report an open task with no `{tier:}` marker as a warning of a new kind `:tier`, comparing tier names as strings; a missing tier SHALL never refuse a check, an approval or a launch. A `{key: value}` inside backticks SHALL NOT count as a marker, and readiness SHALL warn for a task that carries two markers of one key.

#### Scenario: an unknown tier is reported {#verification/FR-9144/S1}
- **GIVEN** a change whose task 1.1 carries `{tier: cheap}` and task 1.2 `{tier: mechanical}`, under the default settings
- **WHEN** the tree check runs
- **THEN** it names task 1.1, `cheap` and the four default names, and nothing for 1.2

#### Scenario: a product's own list {#verification/FR-9144/S2}
- **GIVEN** `openspec: [tiers: [:mechanical, :standard]]` and a task carrying `{tier: deep}`, and another task with no tier
- **WHEN** the tree check and the readiness check run
- **THEN** the tree check names the `deep` task, and readiness gives one `:tier` warning for the task with no tier

#### Scenario: a marker in backticks is text {#verification/FR-9144/S3}
- **GIVEN** a task line `{tier: mechanical} Tell the planner to write a `{tier:}` on each task`
- **WHEN** its markers are read
- **THEN** its tier is `mechanical` and readiness reports no duplicate marker

### Requirement: `verification/FR-9145` - tiers are assigned by rule at approval and by command

`Gatehouse.OpenSpec.Tier.assign/2` SHALL give each open task of a change that carries no `{tier:}` marker the first tier of these rules whose name the settings list: `gate` for a task whose `{no-behavior:}` reason starts with `gate`; `deep` for a task of a change whose `blast_radius` is `critical`, or whose text, its indented lines included, names a path listed in `openspec/guards.txt`, a scenario id of a capability listed in `openspec: [deep_capabilities:]` (default `[]`), or a field listed in `openspec: [tenant_fields:]` (default `["tenant_id"]`); `mechanical` for any other `{no-behavior:}` task, or a task that names at least one path and whose named paths are all under `docs/`, `priv/repo/seeds`, `config/` or end in `.md`; `standard` for a task whose text, its indented lines included, names a file path and a scenario id; else `deep`. A task that carries a tier SHALL keep it, except that a carried `mechanical` or `standard` tier SHALL be raised to `deep` when the `deep` rule matches, and the assignment SHALL name the rule that raised it. `mix gatehouse.openspec.approve` SHALL write the assigned markers at the end of each task line in the approval's commit. `mix gatehouse.openspec.tier [CHANGE...]` SHALL print each assignment it would make over the named changes, or every open change, and with `--write` write them.

#### Scenario: the rules {#verification/FR-9145/S1}
- **GIVEN** a `coupled` change with task 1.1 naming only `docs/agents/testing.md`, task 2.1 naming `lib/foo.ex` and `cap/FR-1/S1`, task 2.2 naming `lib/bar.ex` and no scenario, task 2.3 carrying `{tier: mechanical}` and naming `lib/baz.ex`, task 2.4 naming no path and no scenario, task 2.5 naming `lib/qux.ex` and `cap/FR-2/S1` with an indented line naming `tenant_id`, task 2.6 carrying `{tier: standard}` and naming `lib/acl.ex` and `access/FR-3/S1` under `openspec: [deep_capabilities: ["access"]]`, and task 3.1 `{no-behavior: gate runs; no logic}`
- **WHEN** tiers are assigned
- **THEN** 1.1 is `mechanical`, 2.1 `standard`, 2.2 `deep`, 2.3 stays `mechanical`, 2.4 is `deep`, 2.5 is `deep`, 2.6 is raised to `deep` naming `deep_capabilities`, and 3.1 is `gate`

#### Scenario: approval writes them {#verification/FR-9145/S2}
- **GIVEN** a draft change whose two tasks carry no tier
- **WHEN** it is approved with `commit: true`
- **THEN** the approval commit holds `tasks.md` with a `{tier:}` marker on both lines, and the change is `approved`

#### Scenario: the command over approved changes {#verification/FR-9145/S3}
- **GIVEN** two approved changes with untiered open tasks and one ticked task
- **WHEN** `mix gatehouse.openspec.tier` runs, then with `--write`
- **THEN** the first run prints each assignment and writes nothing; the second writes the markers on the open tasks only
