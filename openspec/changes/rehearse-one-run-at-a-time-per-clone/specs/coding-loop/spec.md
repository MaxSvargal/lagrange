## ADDED Requirements

### Requirement: `coding-loop/FR-1912` - two rehearsals never share one rehearsal clone at once

A rehearsal run of `lagrange-rehearse` (`coding-loop/FR-473`) SHALL hold an exclusive lock on `.git/lagrange-rehearse.lock` in its repository's rehearsal clone from before it fetches the lane until its record is committed and the lane is pushed, so a second run of the same clone starts its fetch only after the first has pushed or failed. A run that finds the lock held SHALL write the line `waiting for rehearsal clone lock` once to its log and wait, with no timeout.

#### Scenario: two lanes rehearsed at once on one clone {#coding-loop/FR-1912/S1}
- **GIVEN** a rehearsal clone and two lanes, each holding its own change
- **WHEN** two runs start at the same time, one per lane
- **THEN** both pass, the rehearsals never overlap, each lane gains one commit holding only its own change's `rehearsal.txt`, and exactly one run's log says it waited for the clone lock
