## ADDED Requirements

### Requirement: `deployment/FR-317` - the prepush seat count binds every start

`lagrange-prepush` SHALL hold a lock from reading the active units to starting its own, and SHALL count every active `lagrange-prepush-*` unit, whatever seat it records and whoever started it, `lagrange-green` included. A start while that count is `PREPUSH_SEATS` or more SHALL be refused, naming the running units, and SHALL start nothing, so starts that arrive together never run more units than seats.

#### Scenario: units with no recorded seat fill the seats {#deployment/FR-317/S1}
- **GIVEN** `PREPUSH_SEATS=2` and two active prepush units that record no seat
- **WHEN** a start arrives
- **THEN** it is refused naming `all 2 seats` and `systemd-run` is not called

#### Scenario: starts that arrive together stay within the seats {#deployment/FR-317/S2}
- **GIVEN** `PREPUSH_SEATS=2` and three starts of different branches at once
- **WHEN** they all run
- **THEN** exactly two start a unit and one is refused

#### Scenario: a stale start lock is taken over {#deployment/FR-317/S3}
- **GIVEN** a start lock left by a holder that is gone: a dead pid, or no pid and older than a minute
- **WHEN** a start arrives
- **THEN** it takes the lock and starts its unit

### Requirement: `deployment/FR-318` - a newer commit supersedes the older proof of its branch

A start of a branch other than `main` SHALL cancel, as `--cancel` does, each active run of the same branch whose sha is an ancestor of the new sha, and SHALL append `superseded by <short>` to that run's log; the cancelled run's exit file SHALL hold 130. A run of `main` SHALL never be cancelled by a start.

#### Scenario: a descendant cancels its ancestor's proof {#deployment/FR-318/S1}
- **GIVEN** an active run of a commit on branch `lane`
- **WHEN** a start arrives for a descendant commit of branch `lane`
- **THEN** the older run's exit file holds 130, its log holds `superseded by <short>`, and the new unit starts

#### Scenario: a run of main is left alone {#deployment/FR-318/S2}
- **GIVEN** an active run of a commit on `main`
- **WHEN** a start arrives for a descendant commit of `main`
- **THEN** the older run is not cancelled and the new unit starts

#### Scenario: a run that is not an ancestor is left alone {#deployment/FR-318/S3}
- **GIVEN** an active run of a commit on branch `lane`
- **WHEN** a start arrives for a sibling commit of branch `lane`
- **THEN** the older run is not cancelled
