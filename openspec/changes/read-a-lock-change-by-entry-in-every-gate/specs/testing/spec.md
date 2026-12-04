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

### Requirement: `testing/FR-1734` - a `--since` gate run narrows a `.gatehouse.exs` change by its sections

When `.gatehouse.exs` changed since the `--since` ref, the gate run SHALL
compare the two evaluated files section by section and SHALL add, for
each changed section, the source file of the module whose schema owns it
(`gates/FR-036`), rather than running every step whole. A change to
`tests:` or `gates:`, to a section no schema owns, or a file that fails
to evaluate on either side SHALL run every step whole, naming the
reason.

#### Scenario: one changed section scopes to its owner {#testing/FR-1734/S1}
- **GIVEN** a section `openspec:` owned by a module in app A, and the only change since the ref is a key under `openspec:`
- **WHEN** the gate runs with `--since`
- **THEN** the steps scoped by paths run for A and not for app B, and the run does not print "every step runs whole"

#### Scenario: an unowned section runs whole {#testing/FR-1734/S2}
- **WHEN** the only change is a top-level key no schema owns
- **THEN** every step runs whole and the line names that key

### Requirement: `testing/FR-1735` - a step's key holds only the settings sections it reads

A keyed step's key SHALL hold, in place of the whole `.gatehouse.exs`,
its `tests:` and `gates:` sections and the sections owned by modules its
check reaches. A step over the whole tree SHALL hold the whole file.

#### Scenario: a section outside a step keeps its key {#testing/FR-1735/S1}
- **GIVEN** a keyed step whose check reaches no owner of `openspec:`
- **WHEN** only a key under `openspec:` changes
- **THEN** the step's key is unchanged and its recorded pass is reused

#### Scenario: a section the step reads changes its key {#testing/FR-1735/S2}
- **WHEN** a key under a section owned by a module the step's check reaches changes
- **THEN** the step's key changes
