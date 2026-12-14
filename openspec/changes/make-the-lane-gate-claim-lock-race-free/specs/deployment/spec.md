## ADDED Requirements

### Requirement: `deployment/FR-1939` - the lane-gate claim lock is race-free and never ends red

A claim of the lane-gate claim lock (`deployment/FR-447`) SHALL remove a stale lock only under a removal lock held by
one waiter at a time, and only when, read again under it, the lock still names the dead pid the waiter judged, or still
names no pid and is older than a minute. A claimer whose pid write fails, or whose lock then names another pid, SHALL
claim again. A release SHALL remove the lock only when it names the releaser. A claim that cannot take the lock within
its bound SHALL end with exit 75; a failure inside the claim SHALL NOT end the entry with exit 1.

#### Scenario: a lock removed before its pid was written is claimed again {#deployment/FR-1939/S1}
- **GIVEN** a free seat and a claim lock that another process removes right after this entry created it
- **WHEN** a bundle arrives for `precommit`
- **THEN** the entry takes the claim lock again, runs the gate, exits 0 and prints no `No such file or directory`

#### Scenario: a stale removal spares a lock taken after the dead pid was read {#deployment/FR-1939/S2}
- **GIVEN** a claim lock naming a dead pid, replaced by a lock of a live process L after the entry read the dead pid
- **WHEN** a bundle arrives for `precommit`
- **THEN** while L lives the lock still names L and the gate has not run; once L is gone the entry takes the lock, runs
  the gate and exits 0

#### Scenario: a dead claimer's lock is taken over {#deployment/FR-1939/S3}
- **GIVEN** a claim lock naming a dead pid
- **WHEN** a bundle arrives for `precommit`
- **THEN** the entry takes the claim lock, runs the gate and exits 0
