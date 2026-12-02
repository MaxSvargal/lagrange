## ADDED Requirements

### Requirement: `testing/FR-1732` - a `--since` gate run narrows a lock change by its entries

When `mix.lock` changed since the `--since` ref, the gate run SHALL
compare the two locks and SHALL scope its steps to the apps that reach
a changed entry, as `testing/FR-1494` finds them, rather than running
every step whole. A lock it cannot read on either side SHALL run every
step whole, naming the lock.

#### Scenario: one bumped entry scopes to the apps that use it {#testing/FR-1732/S1}
- **GIVEN** apps A and B, where only A depends on `req`, and the only change since the ref is the `req` entry of `mix.lock`
- **WHEN** the gate runs with `--since`
- **THEN** the steps scoped by paths run for A and not for B, and the run does not print "every step runs whole"

#### Scenario: an unreadable lock runs whole {#testing/FR-1732/S2}
- **WHEN** the base's `mix.lock` does not parse
- **THEN** every step runs whole and the line names `mix.lock`

### Requirement: `testing/FR-1733` - a step's key holds only the lock entries its apps reach

A keyed step's key SHALL hold, in place of the whole `mix.lock`, the
entries of the dependencies that the apps of its matched files reach. A
step over the whole tree, or with a matched file outside any app, SHALL
hold the whole lock.

#### Scenario: a bump outside a step's apps keeps its key {#testing/FR-1733/S1}
- **GIVEN** a step whose paths match only app B, which does not reach `req`
- **WHEN** only the `req` entry of `mix.lock` changes
- **THEN** the step's key is unchanged and its recorded pass is reused

#### Scenario: a bump inside a step's apps changes its key {#testing/FR-1733/S2}
- **WHEN** a step's paths match app A, which reaches `req`, and the `req` entry changes
- **THEN** the step's key changes
