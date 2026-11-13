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
