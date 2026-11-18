Freeze reason: RESHER holds four changes exclusive by hand for want of write locks.

## ADDED Requirements

### Requirement: `verification/FR-1022` — a module an open change uses and another adds is a dependency

`mix gatehouse.openspec.status` SHALL report an open change A that uses
a module the tree does not define while an open change B's contract lists
it under `resources:` with `operation: added`, when B is not reachable
from A through `depends_on`, naming A, B and the module. A use SHALL be a
backticked module name in A's proposal, design, tasks or specs outside
fenced code, or a relationship `destination:` in A's contract. A module
SHALL count as defined only when it is one the tree defines by that exact
name. Two open contracts adding one module SHALL be reported naming both.
These findings SHALL block when `GATEHOUSE_ACTOR` is `agent` and warn
otherwise.
`--fix` SHALL add B to A's `depends_on` and change nothing else in the
file, and SHALL add nothing that would close a cycle.

#### Scenario: a missing dependency {#verification/FR-1022/S1}
- **GIVEN** open change B whose contract adds `App.Ledger`, and open change A whose tasks name `App.Ledger` and whose `depends_on` is empty
- **WHEN** the status check runs
- **THEN** it warns naming A, B and `App.Ledger`, the same tree blocks with `GATEHOUSE_ACTOR=agent`, and after `--fix` A's `depends_on` holds B and its other lines are unchanged

#### Scenario: reached through another change {#verification/FR-1022/S2}
- **GIVEN** A depends on C and C depends on B, which adds the module A names
- **WHEN** the status check runs
- **THEN** it reports nothing for A

#### Scenario: a module already in the tree {#verification/FR-1022/S3}
- **GIVEN** A names `App.Accounts`, which the tree defines, and B's contract lists it as `modified`
- **WHEN** the status check runs
- **THEN** it reports nothing for A

#### Scenario: two adders {#verification/FR-1022/S4}
- **WHEN** two open contracts both add `App.Ledger`
- **THEN** the check reports both changes, and `--fix` adds no dependency for that module

#### Scenario: a prefix is not a definition {#verification/FR-1022/S5}
- **GIVEN** the tree defines `X.App.Ledger.Y`, B's contract adds `App.Ledger`, and A names `App.Ledger`
- **WHEN** the status check runs
- **THEN** it reports A, B and `App.Ledger`

#### Scenario: a fix that would close a cycle {#verification/FR-1022/S6}
- **GIVEN** B depends on A, and A names a module B adds
- **WHEN** `--fix` runs
- **THEN** A's `depends_on` is unchanged, and the cycle finding names A and B

### Requirement: `verification/FR-1025` — a change's locks are derived from its contract

`mix gatehouse.openspec.locks [CHANGE...] [--json]` SHALL print, for each
open change, a shape lock on each resource its contract lists with
`operation: modified` or `removed`. A resource the contract adds SHALL
take no lock.

#### Scenario: a shape change {#verification/FR-1025/S1}
- **GIVEN** a contract that lists the existing `App.Stock.Item` as `modified` with one added attribute, and adds `App.Stock.Lot`
- **WHEN** `locks` runs for the change
- **THEN** it prints a shape lock on `App.Stock.Item` and nothing for `App.Stock.Lot`

### Requirement: `verification/FR-1032` - a change that writes a resource it does not reshape takes a write lock

A contract SHALL be able to list, under `writes:`, resources whose rows
the change posts or reposts without changing their shape, each with a
`reason:`. `mix gatehouse.openspec.locks` SHALL print a shared write lock
for each such resource, and SHALL report two open changes as conflicting
when one holds a shape lock and the other a write lock on the same
resource and neither is reachable from the other through `depends_on`.
Two write locks on one resource SHALL NOT conflict.

#### Scenario: a repost beside a reshape {#verification/FR-1032/S1}
- **GIVEN** open change A whose contract lists `App.Stock.Movement` as `modified`, and open change B whose contract lists it under `writes:` with a reason
- **WHEN** `locks --json` runs
- **THEN** it prints a shape lock for A, a write lock for B, and one conflict naming A, B and `App.Stock.Movement`

#### Scenario: ordered changes do not conflict {#verification/FR-1032/S2}
- **GIVEN** the changes of S1, with B depending on A
- **WHEN** `locks --json` runs
- **THEN** it prints both locks and no conflict

#### Scenario: two writers share {#verification/FR-1032/S3}
- **GIVEN** two open changes both listing `App.Stock.Movement` under `writes:` and neither modifying it
- **WHEN** `locks --json` runs
- **THEN** it prints two write locks and no conflict
