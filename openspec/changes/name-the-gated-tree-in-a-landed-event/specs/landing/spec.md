## ADDED Requirements

### Requirement: `coding-loop/FR-1575` - a LANDED event names the gated tree, the pushed commit and the mirror's main

After a landing the lander SHALL read the mirror's `main` tip and write the `LANDED` event with `gated=` the tree the gate passed, `pushed=` the commit it pushed and `main=` the tip it read. When a path outside the train's approval commits differs between the gated tree and the pushed commit's tree, the event SHALL carry `drift=` naming those paths.

#### Scenario: approvals after the gate {#coding-loop/FR-1575/S1}
- **GIVEN** a train whose gated tree T is followed by two approval commits and a push
- **WHEN** the landing is recorded
- **THEN** the event names `gated=T`, `pushed=` the approval tip and `main=` the mirror's tip, and carries no `drift=`

#### Scenario: main moved after the push {#coding-loop/FR-1575/S2}
- **GIVEN** a push followed by another commit on the mirror before the event
- **WHEN** the event is written
- **THEN** `main=` is the later tip and `pushed=` is the train's commit

#### Scenario: an unexpected path is named {#coding-loop/FR-1575/S3}
- **GIVEN** a pushed commit whose tree differs from the gated tree in a path no approval commit touched
- **WHEN** the event is written
- **THEN** it carries `drift=` naming that path
