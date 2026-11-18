## ADDED Requirements

### Requirement: `gates/FR-043` - `mix gatehouse.githooks` is the only installer of git hooks and merge drivers

`mix gatehouse.githooks` SHALL set `core.hooksPath` to the dispatcher
directory of `gates/FR-044`, register every merge driver the platform
ships from one table, `bookkeeping` included, and write the resolved
settings of `gates/FR-039`. A `core.hooksPath` naming a directory that is
neither the dispatcher nor a gatehouse's `priv/githooks` SHALL be kept
and named in the output. `mix gatehouse.githooks --check` SHALL fail
naming the file and line when the project's `mix.exs` sets
`core.hooksPath` or a `merge.*` key itself, and naming each driver whose
registered command differs from the table.

#### Scenario: one run sets everything {#gates/FR-043/S1}
- **GIVEN** a fresh clone with deps fetched and no `core.hooksPath`
- **WHEN** `mix gatehouse.githooks` runs
- **THEN** `core.hooksPath` is `.gatehouse/hooks`, `merge.bookkeeping.driver`, `merge.tasks.driver` and `merge.regenerate.driver` hold the table's commands, and `config.json` exists under the common git directory

#### Scenario: an inline installer is a finding {#gates/FR-043/S2}
- **GIVEN** a fixture `mix.exs` whose `setup` alias runs a function calling `git config core.hooksPath`
- **WHEN** `mix gatehouse.githooks --check` runs
- **THEN** it exits 1 naming `mix.exs` and the line

#### Scenario: a product's own hooks path is kept and named {#gates/FR-043/S3}
- **GIVEN** `core.hooksPath` set to `.githooks`
- **WHEN** `mix gatehouse.githooks` runs
- **THEN** `core.hooksPath` is still `.githooks`, and the output names it as not gatehouse's

### Requirement: `gates/FR-044` - a tracked dispatcher runs this worktree's hooks or refuses loudly

`mix gatehouse.githooks` SHALL write `.gatehouse/hooks/pre-commit`,
`commit-msg` and `pre-push`, each a short generated script that resolves
the gatehouse hooks directory of its own worktree from `hooks_dir` in
`config.json` and runs the hook of its name there with the same
arguments and standard input. When `config.json` or the target hook is
missing, the dispatcher SHALL exit 1 printing the missing path and `run
mix setup in <worktree>`. `mix gatehouse.githooks --check` SHALL fail when
a tracked dispatcher script differs from what the installer writes.

#### Scenario: a worktree with no deps refuses a commit {#gates/FR-044/S1}
- **GIVEN** a checkout set up with `mix gatehouse.githooks`, and a new linked worktree with no `deps/`
- **WHEN** a commit is made in the worktree
- **THEN** the commit is refused, and the message names the missing hooks directory and `run mix setup`

#### Scenario: a set-up worktree runs its own hook {#gates/FR-044/S2}
- **GIVEN** two worktrees whose gatehouse hooks directories differ, each with a `pre-commit` that writes its own path to a file
- **WHEN** a commit is made in each
- **THEN** each file names the hook of its own worktree

#### Scenario: a hand-edited dispatcher {#gates/FR-044/S3}
- **GIVEN** `.gatehouse/hooks/pre-push` edited to `exit 0`
- **WHEN** `mix gatehouse.githooks --check` runs
- **THEN** it exits 1 naming the file

### Requirement: `gates/FR-045` - hooks read the base and the trunk from the resolved settings

The shipped hooks SHALL read `base` and `githooks.trunk`, the branches a push to
which is a trunk push (by default the base alone), from `config.json`,
and SHALL NOT read `.gatehouse.exs`. When `mix gatehouse.config --fresh`
reports the file stale, a hook SHALL run `mix gatehouse.config --write`
before it reads it.

#### Scenario: a computed base {#gates/FR-045/S1}
- **GIVEN** `base: System.get_env("PRODUCT_BASE", "main")` with `PRODUCT_BASE=develop` at install, and an agent actor on branch `develop`
- **WHEN** a commit is made
- **THEN** the hook refuses it as a commit on the base branch

#### Scenario: a trunk that is not main {#gates/FR-045/S2}
- **GIVEN** `githooks: [trunk: ["develop"]]` and no recorded pass for the head
- **WHEN** the head is pushed to `refs/heads/develop`
- **THEN** the push hook treats it as a trunk push and refuses it naming the missing pass

#### Scenario: no hook reads the source {#gates/FR-045/S3}
- **WHEN** the shipped hooks under `priv/githooks` are searched for `.gatehouse.exs`
- **THEN** no line reads it

### Requirement: `gates/FR-046` - commit message rules are one configurable check

A `commit_msg` check SHALL judge a message file with the options
`subject_max` (default 72), `subject_target` (50), `mood` (`:imperative`
or `:any`), `subject_period` (`:forbid` or `:allow`), `body_width` (72)
and `forbid` (character classes, by default those of the `text`
settings), and SHALL report each finding with the fix id the hooks name
today. `mix gatehouse.step commit_msg --file MSG` SHALL run it with exit
0 for pass, 1 for a block and 75 when it cannot run. The `commit-msg`
hook SHALL call it after the repair and refuse the commit on exit 1 or
75, naming `run mix setup` on 75.

#### Scenario: a long subject with a period {#gates/FR-046/S1}
- **GIVEN** a message whose subject is 80 characters and ends in a period
- **WHEN** `mix gatehouse.step commit_msg --file MSG` runs
- **THEN** it exits 1 with `commit_msg.subject_long` and `commit_msg.subject_period`

#### Scenario: a configured limit {#gates/FR-046/S2}
- **GIVEN** `commit_msg: [subject_max: 100]` and an 80-character subject
- **WHEN** the check runs
- **THEN** it exits 0

#### Scenario: a forbidden character class {#gates/FR-046/S3}
- **GIVEN** `text: [cyrillic: :forbid]` and a body line holding a Cyrillic word
- **WHEN** a commit is made
- **THEN** the hook refuses it with `commit_msg.cyrillic` and the line number

#### Scenario: the check cannot run {#gates/FR-046/S4}
- **GIVEN** a worktree whose build cannot compile the check
- **WHEN** a commit is made
- **THEN** the hook refuses it naming `run mix setup`, and no message passes unchecked

### Requirement: `gates/FR-047` - the push hook runs what the settings name

The push hook SHALL take the gate whose recorded pass a trunk push needs
from `githooks.push.trunk_gate` (default `prepush`) and the task a branch push
runs from `githooks.push.branch_task` (default `gatehouse.openspec.check`).
`mix gatehouse.githooks --check` SHALL fail naming the alias when the
project's `mix.exs` defines an alias named like the branch task while no
task module of that name exists in the project.

#### Scenario: a branch push runs the configured task {#gates/FR-047/S1}
- **GIVEN** `githooks: [push: [branch_task: "gatehouse.openspec.check"]]`
- **WHEN** a branch is pushed
- **THEN** the hook runs `mix gatehouse.openspec.check` and its exit decides the push

#### Scenario: a shadowing alias {#gates/FR-047/S2}
- **GIVEN** `githooks: [push: [branch_task: "openspec.check"]]` and an alias `"openspec.check": ["cmd openspec validate --all --strict"]` with no `Mix.Tasks.Openspec.Check` in the project
- **WHEN** `mix gatehouse.githooks --check` runs
- **THEN** it exits 1 naming the alias and the task it shadows

#### Scenario: an alias that wraps its own task {#gates/FR-047/S3}
- **GIVEN** `branch_task: "openspec.check"`, an alias of that name, and a task module `Mix.Tasks.Openspec.Check` in the project
- **WHEN** `mix gatehouse.githooks --check` runs
- **THEN** it reports no shadowing alias
