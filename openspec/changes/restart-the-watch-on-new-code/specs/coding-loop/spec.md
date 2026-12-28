## ADDED Requirements

### Requirement: `coding-loop/FR-310` - the watch restarts on new code instead of running mixed code

`mix lagrange.loop watch` SHALL record, when its BEAM starts and before
its first tick, the identity of the code it runs: the SHA-256 of the
checkout's `mix.lock`, and the loaded modules of the applications built
from a path or git source. Before each tick the watch SHALL compare the
identity on disk with the one it recorded; the code has changed when the
lock digest differs or any of those loaded modules reads `modified` by
`:code.module_status/1`. A module whose object file was compiled from the
running Lagrange commit in another directory is not changed: a product's
landing swaps in such a build, and only the source path in it differs.
From the first check that sees a change the
watch SHALL run no tick: it SHALL fetch nothing and start no loop, no
plan run and no staging deploy. The watch SHALL print one line naming
the old and the new lock digest, the count of modified modules and the
first of them, and SHALL exit with status 75 once two consecutive checks
read the same new identity and no loop runs inside its BEAM, or 30
minutes after the first check that saw the change, whichever is first.
A watch whose code has not changed since its BEAM started SHALL NOT exit
for this reason, so one change on disk SHALL cause at most one exit of
each watch that loaded the old code. The OS service of
`coding-loop/FR-141` SHALL start the watch again after an exit 75.

#### Scenario: a module changed on disk is seen {#coding-loop/FR-310/S1}
- **GIVEN** a fixture module compiled into a temporary code path, loaded, and the identity recorded
- **WHEN** the module is compiled again on disk with another body, and the identity is checked
- **THEN** the check reports a change naming that module and an unchanged lock digest, and a check before the recompile reported none

#### Scenario: a changed lock starts nothing {#coding-loop/FR-310/S2}
- **GIVEN** a watch over a fixture repository with one approved, planned change it would start, whose `mix.lock` is rewritten after the identity was recorded
- **WHEN** the watch's next tick is due
- **THEN** no loop row, no plan run and no `watch_started` event is created, the base is not fetched, and the watch prints one line holding the old and the new lock digest

#### Scenario: the watch exits 75 once the new code is stable {#coding-loop/FR-310/S3}
- **GIVEN** a watch that saw a change on its last check and runs no loop in its BEAM
- **WHEN** the next check reads the same new identity
- **THEN** the watch exits with `{:shutdown, 75}` and has printed the change line exactly once

#### Scenario: a build still being written holds the exit {#coding-loop/FR-310/S4}
- **GIVEN** a watch that saw a change on its last check
- **WHEN** the next check reads another new identity, a second module modified since
- **THEN** the watch does not exit and starts nothing, and it exits 75 on the first later check that reads the same identity twice

#### Scenario: unchanged code keeps the watch running {#coding-loop/FR-310/S5}
- **GIVEN** a watch whose identity was recorded at its start and whose code on disk has not changed, including a watch just started again after an exit 75
- **WHEN** ten ticks run
- **THEN** the watch neither exits nor prints a change line, and each tick starts what the start rule allows

#### Scenario: the service unit starts the watch again on 75 {#coding-loop/FR-310/S6}
- **GIVEN** a host profile with service `systemd`, and one with service `launchd`
- **WHEN** `setup` writes the unit
- **THEN** the systemd unit holds `Restart=on-failure` and `RestartForceExitStatus=75`, and the launchd agent holds `KeepAlive` with `SuccessfulExit` false

### Requirement: `coding-loop/FR-311` - a run that meets changed code is resumed, not failed

A loop or plan run SHALL check the identity of `coding-loop/FR-310` at
its safe points: before each coder turn and before each gate check. On a
change it SHALL record a `code_changed` run event naming the old and the
new identity and the safe point, keep its branch and its task states,
and exit with status 75 without recording an outcome; in its own unit
(`coding-loop/FR-262`) the unit SHALL start it again on the new code,
and inside the watch's BEAM the watch's exit leaves it to the next watch
as an orphan (`coding-loop/FR-015`). A run that crashes with an
`UndefinedFunctionError`, an `:undef` error or a `:badfun` error while
the identity check reports a change SHALL be recorded the same way, as
an environment failure of kind `code_changed` with the error's first
line: no `crashed` event, no `failed` outcome, no failed task and no
attempt counted. The same error while the identity is unchanged SHALL
stay a crash and end the loop `failed`, as today. An orphaned loop whose
newest event before the orphaning is `code_changed` SHALL NOT count
toward `coding-loop/FR-015`'s three orphanings, and a plan run that ended
so SHALL NOT be held by `coding-loop/FR-281`.

#### Scenario: a loop parks at its next turn on changed code {#coding-loop/FR-311/S1}
- **GIVEN** a running code loop of a fixture change whose identity changes while its first coder turn runs
- **WHEN** the loop reaches its second coder turn
- **THEN** it records one `code_changed` event naming the old and the new identity and `turn`, starts no second turn, keeps the first task's commit on its branch, exits with `{:shutdown, 75}` and its loop row has no outcome

#### Scenario: an undefined function on changed code is an environment failure {#coding-loop/FR-311/S2}
- **GIVEN** a loop the watch started whose run raises `UndefinedFunctionError` for `Lagrange.Loop.Git.start_point/3`, and an identity check that reports a change
- **WHEN** the run ends
- **THEN** the loop has a `code_changed` event of kind environment with the error's first line, no `crashed` event, no outcome, no task run marked failed, and the process exits with `{:shutdown, 75}`

#### Scenario: an undefined function on unchanged code stays a crash {#coding-loop/FR-311/S3}
- **GIVEN** the same raising run and an identity check that reports no change
- **WHEN** the run ends
- **THEN** the loop has a `crashed` event, ends `failed`, and has no `code_changed` event

#### Scenario: a plan run parked on changed code runs again {#coding-loop/FR-311/S4}
- **GIVEN** a plan run of a fixture change that recorded `code_changed` and was then orphaned, with the change text unchanged
- **WHEN** the next watch ticks on the new code
- **THEN** it starts a plan run of that change again, and the change is not listed as held by `coding-loop/FR-281`

#### Scenario: code restarts do not use up the orphan limit {#coding-loop/FR-311/S5}
- **GIVEN** a change whose four code loops were each orphaned after a `code_changed` event
- **WHEN** the watch ticks
- **THEN** it starts the change again from the branch of its newest loop, writes no exhausted inbox item, and a fifth loop orphaned without a `code_changed` event counts as the first of three
