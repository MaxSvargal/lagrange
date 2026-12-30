## ADDED Requirements

### Requirement: `coding-loop/FR-12439` - a runner's commit killed at its bound is made once more

When a `git commit` that carries the runner's environment is killed at its bound (`coding-loop/FR-10319`), the loop SHALL remove the index lock the killed git left and SHALL make the same commit once more. A second kill SHALL fail with status 124, naming the bound and the last lines the commit hook logged, and SHALL leave no index lock. A commit without the runner's environment SHALL be made once and its index lock SHALL stay.

#### Scenario: a hook that is slow once {#coding-loop/FR-12439/S1}
- **GIVEN** a git whose first commit outruns its bound and leaves an index lock
- **WHEN** the runner commits
- **THEN** the commit is made at the second try and the branch holds it once

#### Scenario: a hook that is slow twice {#coding-loop/FR-12439/S2}
- **GIVEN** a git whose every commit outruns its bound while the hook logs `Compiling 900 files`
- **WHEN** the runner commits
- **THEN** it is tried twice, fails with 124 naming the bound and that line, and no index lock is left

#### Scenario: a person's checkout {#coding-loop/FR-12439/S3}
- **GIVEN** the git of S2
- **WHEN** the loop commits without the runner's environment
- **THEN** it is tried once and the index lock stays

## MODIFIED Requirements

### Requirement: `coding-loop/FR-10319` - bounded git calls and runtime copies, and a migrated switch

A git call of the loop SHALL be killed after its bound, 120 seconds for a
network verb, 3600 for a commit that carries the runner's environment and
600 for any other unless the caller names one, and SHALL
fail with status 124 naming the bound. A runtime switch SHALL remove every
copy, build root and partial copy of the checkout but the running one, and
the new one when it succeeds, whether it succeeds or not. It SHALL apply
the new code's loop migrations (`mix lagrange.loop migrate`) before it
points the unit at that code.

#### Scenario: a hanging fetch {#coding-loop/FR-10319/S1}
- **GIVEN** a git that never returns
- **WHEN** the loop fetches with a bound of 1 second
- **THEN** the call fails with 124 within seconds, naming the bound

#### Scenario: a failed switch leaves no copy {#coding-loop/FR-10319/S2}
- **GIVEN** a watch on a runtime copy with an older copy beside it
- **WHEN** the compile of the new copy fails
- **THEN** only the running copy remains

#### Scenario: the switch migrates first {#coding-loop/FR-10319/S3}
- **GIVEN** a watch on a runtime copy
- **WHEN** it switches
- **THEN** `mix lagrange.loop migrate` ran with the new copy before the drop-in was written

