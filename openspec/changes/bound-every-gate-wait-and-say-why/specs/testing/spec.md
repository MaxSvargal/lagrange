## ADDED Requirements

### Requirement: `testing/FR-1430` - a remote or offloaded run's client stops waiting at a deadline

The client that runs a gate on a host through `lagrange-lane-gate` (the
remote seat of `testing/FR-1347` and the precommit offload of
`testing/FR-1247`) SHALL stop waiting at a deadline counted from the moment
it opens its `ssh`. The deadline SHALL be the host wall time of the run's
kind (`step:NAME` 1800 s, `precommit` 3600 s, `prepush` 14400 s) plus 300 s
of the host's grace plus 60 s, unless `GATEHOUSE_REMOTE_DEADLINE_S` names a
positive number of seconds, which SHALL replace it for every kind; `0`
SHALL turn the deadline off. At the deadline the client SHALL close its
`ssh`, print one line `remote: gave up on HOST after S s (deadline D s
for KIND); last line: LINE`, end the run with exit 124, and record no pass
for its tree. A line the host prints SHALL NOT move the deadline.

#### Scenario: a step that never ends is given up {#testing/FR-1430/S1}
- **GIVEN** `GATEHOUSE_REMOTE_DEADLINE_S=2` and a stub `ssh` on `PATH` that prints the host's seat line for tree T, then `queued` every 0.5 s and never exits
- **WHEN** a remote seat runs `step:package_surface` of tree T
- **THEN** within 4 s the client has closed the stub, printed a line naming the host, `step:package_surface`, the deadline 2 s and `queued`, exited 124, and a later local run of the step finds no pass for T

#### Scenario: the offload gives up the same way {#testing/FR-1430/S2}
- **GIVEN** the stub of S1
- **WHEN** a precommit offloads tree T
- **THEN** the precommit exits 124 within 4 s with the same line for `precommit`, and no pass is recorded for T

#### Scenario: the default deadline follows the kind {#testing/FR-1430/S3}
- **GIVEN** no `GATEHOUSE_REMOTE_DEADLINE_S`
- **WHEN** the client computes the deadline of `step:tree_guards`, `precommit` and `prepush`
- **THEN** it is 2160 s, 3960 s and 14760 s

#### Scenario: a run inside its deadline is untouched {#testing/FR-1430/S4}
- **GIVEN** `GATEHOUSE_REMOTE_DEADLINE_S=5` and a stub `ssh` that prints the seat line, one output line, and exits 0 after 1 s
- **WHEN** a remote seat runs a step
- **THEN** the step passes with the host's output and no deadline line

### Requirement: `testing/FR-1431` - an overload rerun's output reaches the lane as it arrives

The remote rerun of an overload red (`testing/FR-1349`) SHALL print each
line the host sends to the gate's output as the line arrives, prefixed with
`rerun SEAT: ` where SEAT is the seat's name, and SHALL still keep the
whole output for the step's result as it does now. A rerun that the
deadline of `testing/FR-1430` ends SHALL print that deadline line too.

#### Scenario: a waiting rerun is visible {#testing/FR-1431/S1}
- **GIVEN** a stub `ssh` that prints the seat line, then `queued`, then after 2 s `step source_rules passed` and exits 0, and a step that failed over its ceiling
- **WHEN** the overload rerun runs on the stub's seat
- **THEN** the gate's output holds `rerun dev1: queued` before the stub prints its second line, and the step's result holds both lines

#### Scenario: a red rerun keeps its output in the result {#testing/FR-1431/S2}
- **GIVEN** a stub `ssh` whose rerun prints `1 finding` and exits 1
- **WHEN** the overload rerun runs
- **THEN** the gate's output holds `rerun dev1: 1 finding` once, and the step's red result holds `1 finding`

### Requirement: `testing/FR-1432` - every red step leaves a reason that can be read later

The `step_red` event of `testing/FR-1238` SHALL carry `signature`, computed
from the normalised first non-blank line of the step's message as
`verification/FR-1128` keeps a finding, and `class`, one of `finding`,
`test`, `timeout`, `deadline`, `overload`, `environment` and `other`. The
event SHALL hold no text. The first non-blank line itself, cut to 300
bytes, with absolute paths under the checkout made relative, SHALL be
written once per signature to `gatehouse/red-reasons.tsv` beside the event
file. `mix gatehouse.events reds [--since DAYS] [--step NAME]` SHALL list
each red event with its time, gate, step, class and the line of its
signature, and SHALL print `no reason recorded` for an event without one.

#### Scenario: a red finding is explained afterwards {#testing/FR-1432/S1}
- **GIVEN** a gate whose `source_rules` step fails with the message `lib/a.ex:3: os_env: System.get_env/1 outside the config table` over a temporary checkout
- **WHEN** the gate ends and `mix gatehouse.events reds --step source_rules` runs
- **THEN** the event holds `signature` and `class: finding` and no message text, the reasons file holds one row for that signature, and the listing prints the line

#### Scenario: the same red twice writes one reason {#testing/FR-1432/S2}
- **GIVEN** the checkout of S1
- **WHEN** the same red happens twice
- **THEN** there are two events with the same signature and one row in the reasons file

#### Scenario: an old red without a reason is listed honestly {#testing/FR-1432/S3}
- **GIVEN** an event file holding a `step_red` event written before this change
- **WHEN** `mix gatehouse.events reds` runs
- **THEN** that event is listed with `no reason recorded`
