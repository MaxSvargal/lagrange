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
`operation: modified` or `removed`, and a write lock on each module its
contract lists under the top-level `writes:` key. A resource the contract
adds SHALL take no lock. The contract grader SHALL accept `writes:` as a
list of modules and exit 3 naming a module that is neither on the base nor
added by the same contract. The status check SHALL warn about a `critical`
change whose contract has no `writes:` key.

#### Scenario: a shape change {#verification/FR-1025/S1}
- **GIVEN** a contract that lists the existing `App.Stock.Item` as `modified` with one added attribute, and adds `App.Stock.Lot`
- **WHEN** `locks` runs for the change
- **THEN** it prints a shape lock on `App.Stock.Item` and nothing for `App.Stock.Lot`

#### Scenario: writes {#verification/FR-1025/S2}
- **WHEN** a contract holds `writes: [App.Ledger.Entry]`
- **THEN** `locks` prints a write lock on `App.Ledger.Entry`

#### Scenario: a write to nothing {#verification/FR-1025/S3}
- **WHEN** a contract holds `writes: [App.Nowhere]` and no such module is on the base or added
- **THEN** the grader exits 3 naming `App.Nowhere`

#### Scenario: a critical change without writes {#verification/FR-1025/S4}
- **WHEN** a `critical` change's contract has no `writes:` key
- **THEN** the status check warns naming the change, and `writes: []` silences it

### Requirement: `verification/FR-1019` — the owner of a resource approves a change to its shape

`openspec: [owners:]` SHALL map a module prefix to the people who own it,
by git email. `mix gatehouse.openspec.approve` (`verification/FR-1008`)
SHALL refuse a change that holds a shape lock (`verification/FR-1025`) on
a module under an owned prefix unless the approving person's git email is
one of that prefix's owners, naming the module and its owners; the
longest matching prefix SHALL decide. Other changes SHALL be approved as
before.

#### Scenario: the owner approves {#verification/FR-1019/S1}
- **GIVEN** `owners: ["App.Ledger": ["ann@example.com"]]` and a change that modifies `App.Ledger.Entry`
- **WHEN** ann@example.com approves it
- **THEN** it is approved

#### Scenario: someone else approves {#verification/FR-1019/S2}
- **WHEN** bob@example.com approves the same change
- **THEN** the command refuses naming `App.Ledger.Entry` and ann@example.com, and the change stays a draft

#### Scenario: a write is not a shape {#verification/FR-1019/S3}
- **GIVEN** a change whose contract only lists `App.Ledger.Entry` under `writes:`
- **WHEN** bob@example.com approves it
- **THEN** it is approved
