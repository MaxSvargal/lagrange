## ADDED Requirements

### Requirement: `coding-loop/FR-335` - inbox reads and does not write

`mix lagrange.loop inbox` SHALL read the tree through `git show` or
`git archive` of HEAD, not through a checkout with `--force` and a clean of
the watch worktree, SHALL pass the host profile, and SHALL write no event.
The withdrawal of a stale ask SHALL move into the watch tick. A run on the
server SHALL finish within the ceiling recorded as `MEASURED` in the
repository's measurements file (2026-11-12: more than 120 s).

#### Scenario: inbox leaves the tree and the log as they were {#coding-loop/FR-335/S1}
- **GIVEN** a stale ask that `withdraw` would withdraw
- **WHEN** `inbox` runs
- **THEN** no event is written, the watch worktree is not touched and the row is shown as stale

#### Scenario: the tick withdraws {#coding-loop/FR-335/S2}
- **GIVEN** the same stale ask
- **WHEN** one watch tick runs
- **THEN** the ask is withdrawn and one event records it

### Requirement: `coding-loop/FR-336` - status is read-only

`mix lagrange.loop status` SHALL NOT call `Inbox.withdraw` or write any
event; it SHALL show a stale ask as stale.

#### Scenario: status writes nothing {#coding-loop/FR-336/S1}
- **GIVEN** a stale ask
- **WHEN** `status` runs
- **THEN** the event count is unchanged

### Requirement: `coding-loop/FR-337` - each subcommand has its flags and its startup

Each `lagrange.loop` subcommand SHALL have its own flag list and refuse
a flag it does not take with usage and exit 64 (`verification/FR-1199`).
`app.config` SHALL load only for `run`, `watch`, `plan` and `rehearse`.

#### Scenario: a flag of another subcommand is refused {#coding-loop/FR-337/S1}
- **GIVEN** `lagrange.loop status --interval 5`
- **WHEN** it runs
- **THEN** it prints the usage of `status` and exits 64

#### Scenario: a read-only subcommand does not start the app {#coding-loop/FR-337/S2}
- **GIVEN** `lagrange.loop roadmap`
- **WHEN** it runs
- **THEN** `app.config` is not run

### Requirement: `coding-loop/FR-338` - --by is person or orchestrator

`priority`, `pause`, `resume` and `approve` of the loop CLI SHALL parse
`--by` through the shared parser (`verification/FR-1198`); a value other
than `person` and `orchestrator` SHALL refuse and exit 64 rather than act
as `person`.

#### Scenario: a typo does not become person {#coding-loop/FR-338/S1}
- **GIVEN** `lagrange.loop priority CHANGE 3 --by orchestratr`
- **WHEN** it runs
- **THEN** it exits 64 and sets no priority

### Requirement: `coding-loop/FR-339` - approve and priority commit by one rule and say so

`lagrange.loop approve` and `gatehouse.openspec.approve` SHALL have one
default: commit, with `--no-commit` to stage only. `lagrange.loop priority`
SHALL name its commit in its `@shortdoc` and its output.

#### Scenario: both approves commit {#coding-loop/FR-339/S1}
- **GIVEN** an unapproved change
- **WHEN** each approve command runs on its own copy of the tree
- **THEN** each makes one commit with `Approved-By:`

#### Scenario: --no-commit stages only {#coding-loop/FR-339/S2}
- **GIVEN** an unapproved change
- **WHEN** `approve CHANGE --no-commit` runs
- **THEN** the files are staged and no commit is made

### Requirement: `coding-loop/FR-340` - pause and resume take one target grammar

`pause` and `resume` SHALL take `[all|staging|unprioritized|stream:N|change:N]`
(the model of `Lagrange.Loop.Hold.target`), replacing the flags `--staging`,
`--unprioritized`, `--stream` and `--change`. The old flags stay for one
release as shims (`verification/FR-1200`).

#### Scenario: one grammar lifts a stream {#coding-loop/FR-340/S1}
- **GIVEN** a hold on stream 3
- **WHEN** `resume stream:3` runs
- **THEN** the hold is lifted and the output names the count lifted
