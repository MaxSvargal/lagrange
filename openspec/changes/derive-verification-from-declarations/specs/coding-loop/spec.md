## ADDED Requirements

### Requirement: `coding-loop/FR-402` - a lane's claim is derived from its change

`Lagrange.Loop.Locks` SHALL derive a change's claim from its files, in
addition to the locks of `coding-loop/FR-016`: a `path:` lock for each path
an open task of `tasks.md` names, a `path:` lock for the tree of each
contract app when an open task names no path, and a `req:` lock for each
requirement its spec deltas modify, remove or rename. Two `path:` locks
SHALL conflict when one path is a prefix of the other; two `req:` locks
SHALL conflict when they name one requirement. Requirement ids a change
only adds SHALL NOT be claimed, since `id_next` reserves them
(`verification/FR-1105`). The claim SHALL be written with the change's
claim ref (`refs/claims/<change>`), so a reader on another host sees it.

#### Scenario: two changes on one file {#coding-loop/FR-402/S1}
- **GIVEN** change A with an open task naming `packages/lagrange_loop/lib/lagrange/loop/locks.ex` and change B with one naming `packages/lagrange_loop/lib/lagrange/loop`
- **WHEN** their claims are compared
- **THEN** they conflict on the `path:` lock, and the conflict names both paths

#### Scenario: two changes modify one requirement {#coding-loop/FR-402/S2}
- **GIVEN** changes A and B whose spec deltas both hold `MODIFIED` `verification/FR-005`
- **WHEN** their claims are compared
- **THEN** they conflict on `req:verification/FR-005`

#### Scenario: added requirements do not conflict {#coding-loop/FR-402/S3}
- **GIVEN** changes A and B that only add requirements to `verification` and name disjoint paths
- **WHEN** their claims are compared
- **THEN** they do not conflict

### Requirement: `coding-loop/FR-403` - every start path refuses a lane whose claim overlaps a live one

The loop's watch, `mix lagrange.loop claim CHANGE` and the lane start
command SHALL each ask one claim check before a lane starts work, and SHALL
refuse a start whose claim conflicts with a live claim, naming the lock,
the holder, its host and the change it holds. A lapsed claim
(`lapse-claims-without-a-heartbeat`) SHALL NOT refuse a start. A refused
start SHALL leave no claim ref and no worktree behind.

#### Scenario: a second lane on one requirement {#coding-loop/FR-403/S1}
- **GIVEN** a live claim of change A by `lane/a` on host `laptop`, holding `req:verification/FR-005`
- **WHEN** `mix lagrange.loop claim B` runs for a change B that modifies `verification/FR-005`
- **THEN** it exits non-zero naming `req:verification/FR-005`, `lane/a`, `laptop` and A, and no ref for B exists

#### Scenario: the watch waits {#coding-loop/FR-403/S2}
- **GIVEN** the same claim of A and an approved, prioritized change B that conflicts with it
- **WHEN** the watch ticks
- **THEN** B is not started and `status` shows it waiting on the lock held by `lane/a`

#### Scenario: a lapsed claim does not refuse {#coding-loop/FR-403/S3}
- **GIVEN** A's claim lapsed
- **WHEN** `mix lagrange.loop claim B` runs
- **THEN** B is claimed
