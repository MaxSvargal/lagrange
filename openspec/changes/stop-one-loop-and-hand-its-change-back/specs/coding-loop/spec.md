## ADDED Requirements

### Requirement: `coding-loop/FR-395` - `stop` ends one loop's running run and keeps its work

`mix lagrange.loop stop --loop ID [--by orchestrator] [--reason TEXT] [--release]`
SHALL, for the live loop of this repository whose id starts with `ID`
(an `ID` that matches no live loop or more than one SHALL exit 1 and
change nothing), do these in order:
- stop the loop's unit (the `owner` of the loop) with the init system's
  stop, so the run's agent process ends;
- leave the run's worktree and every commit on the run's branch in
  place, and run no `git worktree remove`, `git reset`, `git clean` and
  no `git branch -D`;
- finish the run `parked` and the loop `stopped`, naming `--reason` (and
  `--by`, default `person`) on the loop's `loop_ended` event;
- record one `intervention` event with the command `stop` (`coding-loop/FR-275`
  counts it).

Without `--release` the watch's claim on each of the loop's changes
SHALL stay held. With `--release` the command SHALL then drop that claim
as `release` does for a claim of the loop host (`coding-loop/FR-273`
names the same claim), so another checkout or the loop host may take
the change. When the unit does not stop, the command SHALL exit 1 and
record nothing. Only an open run of that loop is touched; no other loop
changes.

#### Scenario: a running loop is stopped and its commits stay {#coding-loop/FR-395/S1}
- **GIVEN** a live loop whose run branch holds two task commits and whose unit is active
- **WHEN** `mix lagrange.loop stop --loop <id> --by orchestrator --reason "worked locally"` runs
- **THEN** it exits 0, the unit is inactive, the loop's outcome is `stopped` with the reason on its `loop_ended` event, the branch still holds both commits and the worktree exists, and one `intervention` event with the command `stop` is recorded

#### Scenario: the claim stays by default {#coding-loop/FR-395/S2}
- **GIVEN** the live loop of S1 and the loop host's claim on its change
- **WHEN** `stop` runs without `--release`
- **THEN** the claim is still held by the loop host and `status` lists the change as claimed

#### Scenario: `--release` drops the claim {#coding-loop/FR-395/S3}
- **GIVEN** the live loop of S1 and the loop host's claim on its change
- **WHEN** `stop --release` runs
- **THEN** the claim is gone and the branch keeps its commits

#### Scenario: an unknown or ended loop {#coding-loop/FR-395/S4}
- **GIVEN** a loop already finished `converged`, and an id prefix that matches no loop
- **WHEN** `stop` runs for each
- **THEN** both exit 1 with a message naming what was not found or already ended, no unit is stopped and no event is recorded

#### Scenario: a unit that will not stop {#coding-loop/FR-395/S5}
- **GIVEN** a live loop whose unit stays active after the stop
- **WHEN** `stop` runs
- **THEN** it exits 1 naming the unit, the loop's outcome is unchanged, no `intervention` event is recorded and the claim is not dropped even with `--release`

### Requirement: `coding-loop/FR-396` - `stop --hold` keeps the loop off a change worked outside it

`mix lagrange.loop stop --loop ID --hold CHANGE` SHALL do what `stop`
does and then place the hold `change:CHANGE` for the repository, with
the reason `stop --hold: CHANGE is worked outside the loop` followed by
`--reason` when given, by `--by`. While the hold is active the watch
SHALL claim and start nothing for CHANGE, SHALL list CHANGE in `status`
as held with who placed the hold, why and that
`mix lagrange.loop resume --change CHANGE` lifts it, and
`mix lagrange.loop run CHANGE` SHALL still start it
(`coding-loop/FR-233` states the same for its hold). Only
`resume --change CHANGE` SHALL lift the hold (`coding-loop/FR-282`);
the generic `resume` SHALL NOT. `--hold` SHALL combine with `--release`:
the claim is dropped and the hold keeps the watch off. A `--hold` that
names a change the stopped loop does not run SHALL be refused before
anything is stopped.

#### Scenario: the watch stays off the held change {#coding-loop/FR-396/S1}
- **GIVEN** a live loop on change C stopped with `--hold C --release`, and C approved and startable
- **WHEN** the watch ticks twice
- **THEN** it starts no loop for C and no claim on C is taken, and `status` lists C as held with `resume --change C` as what lifts it

#### Scenario: `resume --change` hands the change back {#coding-loop/FR-396/S2}
- **GIVEN** the hold of S1
- **WHEN** `mix lagrange.loop resume --change C` runs and the watch ticks
- **THEN** the hold is lifted, one `intervention` event with the command `resume` is recorded and the watch starts C

#### Scenario: a change the loop does not run {#coding-loop/FR-396/S3}
- **GIVEN** a live loop on change C
- **WHEN** `stop --loop <id> --hold OTHER` runs
- **THEN** it exits 1 naming OTHER, the unit is still active and no hold exists

### Requirement: `coding-loop/FR-397` - a stopped loop is not an orphan and is not retried

A loop finished `stopped` SHALL NOT be read by the watch as a loop whose
unit failed (`coding-loop/FR-273`): the watch SHALL record no `orphaned`
event for it, open no item for it, and start the change again from its
branch only when the change is not held and its claim is free. The
loop's outcome SHALL be one of `converged`, `waiting`, `stalled`,
`refused`, `failed` or `stopped`. `log LOOP` and `status` SHALL print
`stopped` with the `--by` and the reason, and `metrics` SHALL count the
`stop` as a manual intervention of its day.

#### Scenario: no orphan and no retry for a stopped loop {#coding-loop/FR-397/S1}
- **GIVEN** a loop stopped with `--hold C` whose unit is no longer active, and `unit_retries` of 1
- **WHEN** the watch ticks
- **THEN** no `orphaned` event and no inbox item exist for the loop and no run of C starts

#### Scenario: the log and the metrics show the stop {#coding-loop/FR-397/S2}
- **GIVEN** a loop stopped by the orchestrator with the reason `worked locally`
- **WHEN** `log <id>` and `metrics --days 1 --json` run
- **THEN** the log prints `stopped`, `orchestrator` and `worked locally`, and the day counts the intervention and is not `unattended`

### Requirement: `coding-loop/FR-436` - `pause --change` holds one change and leaves the others running

`mix lagrange.loop pause --change NAME [--by orchestrator] [--reason TEXT]`
SHALL place the hold `change:NAME` for the repository, by `--by`
(default `person`), with the reason `paused: ` followed by `--reason`
(default `paused`), and the lift `resume --change NAME`. While it is
active the watch SHALL claim and start nothing for NAME
(`coding-loop/FR-396` states the same of the hold `stop --hold` places).
Then, for each live code loop of the repository whose changes include
NAME, the command SHALL stop that loop as `stop --loop ID --release`
does (`coding-loop/FR-395`): its unit stops, its worktree and commits
stay, it finishes `stopped` with the `--by` and the reason, and the loop
host's claim on each of its changes is dropped. A loop whose line holds
other changes than NAME is stopped as a whole, and those other changes
are released unheld, so the watch may start them again. No loop that
does not run NAME SHALL be stopped, and no other change SHALL be held.
The hold is placed before any unit is stopped; when a unit does not stop
the command SHALL exit 1 naming the unit, keep the hold, and leave that
loop's outcome and claim as they were. `resume --change NAME` SHALL lift
the hold (`coding-loop/FR-282`); the generic `pause` and `resume` SHALL
neither place nor lift it. `status` SHALL list each change hold as
`change:NAME` with who set it, why and `resume --change NAME`.

#### Scenario: one change is held and stopped, another keeps running {#coding-loop/FR-436/S1}
- **GIVEN** a live loop on change C and a live loop on change D, each in its own active unit, with the loop host's claims on C and D
- **WHEN** `mix lagrange.loop pause --change C --by orchestrator --reason "worked locally"` runs
- **THEN** it exits 0, C's unit is inactive and its loop is `stopped` with its branch and worktree kept, the claim on C is gone, D's unit is still active and its loop and claim are unchanged, and `status` lists `change:C` set by `orchestrator` with `worked locally` and `resume --change C`

#### Scenario: a held change with no loop is not started and `resume --change` hands it back {#coding-loop/FR-436/S2}
- **GIVEN** changes C and D approved and startable and no live loop
- **WHEN** `pause --change C` runs, the watch ticks, then `resume --change C` runs and the watch ticks again
- **THEN** the first tick starts D and not C, and the second starts C

#### Scenario: a unit that will not stop keeps the hold {#coding-loop/FR-436/S3}
- **GIVEN** a live loop on change C whose unit stays active after the stop
- **WHEN** `pause --change C` runs
- **THEN** it exits 1 naming the unit, the hold `change:C` is active, the loop's outcome is unchanged and the claim on C is still held

#### Scenario: the generic resume leaves a change hold {#coding-loop/FR-436/S4}
- **GIVEN** the hold `pause --change C` placed
- **WHEN** `mix lagrange.loop resume` runs
- **THEN** the hold `change:C` is still active

### Requirement: `coding-loop/FR-437` - each subcommand refuses a switch it does not take

Each `mix lagrange.loop` subcommand SHALL accept only its own switches.
A switch the subcommand does not take, misspelled or belonging to another
subcommand, SHALL make the command exit 1 before it reads or writes
anything, with a message naming the switch, the subcommand and the
switches the subcommand takes (or that it takes none). A switch whose
value has the wrong type SHALL be refused the same way. This holds for
every subcommand the usage text lists.

#### Scenario: a misspelled switch acts on nothing {#coding-loop/FR-437/S1}
- **GIVEN** a repository with no hold
- **WHEN** `mix lagrange.loop pause --chnage C` runs
- **THEN** it exits 1 with a message naming `--chnage`, `pause` and `--change`, and no hold and no `intervention` event exist

#### Scenario: a switch of another subcommand is refused {#coding-loop/FR-437/S2}
- **GIVEN** any repository
- **WHEN** `mix lagrange.loop inbox --json` runs, and `mix lagrange.loop pause --once` runs
- **THEN** each exits 1 naming its switch, and the message for `inbox` says it takes no switch

### Requirement: `coding-loop/FR-438` - `pause` and `resume` record who acted

`--by` SHALL take `person` or `orchestrator` on every subcommand that
accepts it; any other value SHALL be refused with exit 1 naming the
value. `pause` and `resume`, with or without `--change`, `--staging`,
`--unprioritized` or `--stream`, SHALL record the `--by` (default
`person`): `pause` as the hold's `by`, `resume` as the lifted hold's
`lifted_by`, and both on their `intervention` event as `by`. `status`
SHALL show the hold's `by` and `log --person` SHALL list the act as
before (`coding-loop/FR-197`).

#### Scenario: the orchestrator pauses and resumes {#coding-loop/FR-438/S1}
- **GIVEN** a repository with no hold
- **WHEN** `mix lagrange.loop pause --by orchestrator --reason "deploy window"` runs, then `mix lagrange.loop resume --by orchestrator`
- **THEN** the hold `all` was placed `by` `orchestrator` and lifted with `lifted_by` `orchestrator`, `status` showed `set by orchestrator` while it stood, and both `intervention` events carry `by` `orchestrator`

#### Scenario: an unknown actor is refused {#coding-loop/FR-438/S2}
- **GIVEN** a repository with no hold
- **WHEN** `mix lagrange.loop pause --by robot` runs
- **THEN** it exits 1 naming `robot`, and no hold and no `intervention` event exist
