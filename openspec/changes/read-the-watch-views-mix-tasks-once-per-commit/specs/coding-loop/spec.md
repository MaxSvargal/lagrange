## ADDED Requirements

### Requirement: `coding-loop/FR-417` - the watch reads its view's Mix tasks once per commit

When the watch withdraws the waiting runs whose task the picker now skips
(`coding-loop/FR-248`), it SHALL read the Mix tasks its view defines
(`verification/FR-1178`) at most once per commit of the view, and SHALL use
that reading for every waiting run of the tick and for each later tick on the
same commit. A tick on another commit SHALL read them again. A pick on any
tree other than the watch's view SHALL read that tree on every call, as
before. A tick that reads a base SHALL open each `.openspec.yaml`, `tasks.md`
and `contract.yaml` of that base at most once. The parsed metadata and
contracts SHALL be kept by their content outside the watch's process, so a
restarted watch parses only a text it has not seen.

#### Scenario: five waiting runs, one reading {#coding-loop/FR-417/S1}
- **GIVEN** a fixture repository with five waiting runs of one change, and a `git` first on the PATH that counts its calls by subcommand
- **WHEN** the watch ticks once
- **THEN** `git grep` ran 2 times, not 10

#### Scenario: an unmoved base reads nothing {#coding-loop/FR-417/S2}
- **GIVEN** the state after S1
- **WHEN** the watch ticks again and the base commit has not moved
- **THEN** `git grep` ran 0 times in that tick

#### Scenario: a new commit is read again {#coding-loop/FR-417/S3}
- **GIVEN** a waiting run whose task's Verify names `mix fixture.check`, which the base defines, and one tick read that base
- **WHEN** the base moves to a commit that deletes `lib/mix/tasks/fixture.check.ex` and the watch ticks
- **THEN** the run is withdrawn with a reason naming `fixture.check`

#### Scenario: a lane worktree is read each time {#coding-loop/FR-417/S4}
- **GIVEN** a lane worktree whose task's Verify names `mix fixture.new`, which no file defines, and one pick of it that skipped the task
- **WHEN** an untracked `lib/mix/tasks/fixture.new.ex` is written and the worktree is picked again
- **THEN** the second pick runs the task

#### Scenario: a first tick opens each file once {#coding-loop/FR-417/S5}
- **GIVEN** a fixture repository with eight changes, each depending on the ones before it
- **WHEN** a new watch ticks for the first time
- **THEN** each change's `.openspec.yaml`, `tasks.md` and `contract.yaml` was opened exactly once

#### Scenario: a restart parses only what changed {#coding-loop/FR-417/S6}
- **GIVEN** metadata that an earlier process read and kept
- **WHEN** a new process reads the same text and then a changed text
- **THEN** the YAML parser ran for the changed text only

### Requirement: `coding-loop/FR-418` - a tick reports where its time went

Each watch tick SHALL end its summary line with its wall time and the wall
time of each phase in whole milliseconds: reading the base (the pin, the fetch
and the settings), refreshing the view, withdrawing waiting runs and starting
loops. A phase the tick did not reach SHALL be left out.

#### Scenario: the phases are named {#coding-loop/FR-418/S1}
- **GIVEN** a fixture repository with one waiting run and an injected clock that moves 5 ms on each reading
- **WHEN** the watch ticks once
- **THEN** the summary line holds `tick` and `base`, `view`, `withdraw` and `start`, each with a whole number of ms, and the phases add up to no more than the tick
