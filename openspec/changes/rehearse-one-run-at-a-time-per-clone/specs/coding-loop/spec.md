## ADDED Requirements

### Requirement: `coding-loop/FR-1912` - two rehearsals never share one rehearsal clone at once

A rehearsal run of `lagrange-rehearse` (`coding-loop/FR-473`) SHALL hold an exclusive lock on `.git/lagrange-rehearse.lock` in its repository's rehearsal clone from before it fetches the lane until its record is committed and the lane is pushed, so a second run of the same clone starts its fetch only after the first has pushed or failed. A run that finds the lock held SHALL write the line `waiting for rehearsal clone lock` once to its log and wait, with no timeout.

#### Scenario: two lanes rehearsed at once on one clone {#coding-loop/FR-1912/S1}
- **GIVEN** a rehearsal clone and two lanes, each holding its own change
- **WHEN** two runs start at the same time, one per lane
- **THEN** both pass, the rehearsals never overlap, each lane gains one commit holding only its own change's `rehearsal.txt`, and exactly one run's log says it waited for the clone lock

### Requirement: `coding-loop/FR-1994` - a rehearsal ends when its caller ends or its time is up

A rehearsal run of `lagrange-rehearse` SHALL stop its transient unit when the waiting `lagrange-rehearse` process that started it receives `TERM`, `INT` or `HUP`, so a caller that stops the run frees the clone lock (`coding-loop/FR-1912`). The work of a run after it takes the clone lock SHALL be bounded by `REHEARSE_MAX_SECS` of the repository's rehearsal settings, 3600 when unset; a run past the bound SHALL end with exit code 124, write the line `rehearsal timed out after N s` to its log and its exit file, and release the lock. Time spent waiting for the lock SHALL NOT count toward the bound.

#### Scenario: a stopped caller stops its run {#coding-loop/FR-1994/S1}
- **GIVEN** a rehearsal run whose fake `mix` never exits, and a second run of another lane waiting for the clone lock
- **WHEN** the first run's waiting `lagrange-rehearse` process receives `TERM`
- **THEN** the first run's unit is no longer active and the second run takes the lock and passes

#### Scenario: a run past its bound ends {#coding-loop/FR-1994/S2}
- **GIVEN** `REHEARSE_MAX_SECS=2` and a rehearsal run whose fake `mix` never exits
- **WHEN** the run waits for its exit file
- **THEN** it exits 124 within 30 seconds, its log holds `rehearsal timed out after 2 s`, and the clone lock is free
