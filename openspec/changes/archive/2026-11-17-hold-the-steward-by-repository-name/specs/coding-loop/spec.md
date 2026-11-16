## ADDED Requirements

### Requirement: `coding-loop/FR-516` - the steward's hold and digest belong to the repository, not to a checkout's path

`mix lagrange.loop pause --steward` and `resume --steward` SHALL act on the
repository's name, the base name of its main working tree, whichever
checkout of the repository they run in. The steward's pass SHALL read the
hold by that name, so a pause written from one checkout stops a pass run from
another checkout of the same repository before its next action. The steward's
digest item SHALL be kept and listed by the same name, so `mix lagrange.loop
inbox` run in any checkout of the repository lists it.

#### Scenario: a pause from another checkout {#coding-loop/FR-516/S1}
- **GIVEN** two checkouts of one repository, and `pause --steward` run in the first
- **WHEN** the steward's pass runs from the second with an action queued
- **THEN** the pass takes no action and names who paused it, and `resume --steward` run in the first lets the next pass act

#### Scenario: a digest item seen from another checkout {#coding-loop/FR-516/S2}
- **GIVEN** a steward pass run from the second checkout that escalates one trigger
- **WHEN** a person lists the inbox from the first checkout
- **THEN** it lists the steward's digest item with that trigger, once

### Requirement: `coding-loop/FR-517` - a paused steward's unit does not start

The `lagrange-steward` service unit SHALL carry an `ExecCondition` that runs
the steward's check command before `ExecStart`. The check SHALL exit 0 when
the steward is not held, 1 when it is held, printing who set the hold and why,
and 255 when it cannot read the holds. The unit SHALL stay inactive, not
failed, while the steward is held.

#### Scenario: the unit names the check {#coding-loop/FR-517/S1}
- **GIVEN** the `loop_host` role rendered for a host with the steward enabled
- **WHEN** the steward's service unit is read
- **THEN** it has one `ExecCondition` line that runs the check command, before its `ExecStart`

#### Scenario: a held steward does not start {#coding-loop/FR-517/S2}
- **GIVEN** `pause --steward` run in another checkout of the repository
- **WHEN** the check command runs from the steward's checkout
- **THEN** it exits 1 and prints who paused it, and after `resume --steward` it exits 0
