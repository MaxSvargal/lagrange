## ADDED Requirements

### Requirement: `coding-loop/FR-378` - a rehearsal writes nothing into the host's loop database

A rehearsal SHALL run its scratch loop inside a sandbox of the loop's
database that is rolled back when the rehearsal ends, whether the scratch
loop converged, parked or raised, so that no loop, task run, event or inbox
item of the scratch repository remains in the database. The scratch
repository SHALL carry a marker file. Creating a loop, task run, event or
inbox item whose repository root holds that marker, or is a default scratch
path `lagrange-rehearsal-<n>/product`, SHALL be refused outside the sandbox,
naming the root.

#### Scenario: a converged rehearsal leaves no row {#coding-loop/FR-378/S1}
- **GIVEN** a checkout with `packages/lagrange_loop/lib` and a scripted coder that writes the fixture task
- **WHEN** the rehearsal of change `c` runs
- **THEN** it converges and writes `rehearsal.txt` with the scratch loop's status lines, and the database holds no row whose repository root is under the scratch directory

#### Scenario: a parked rehearsal leaves no waiting run {#coding-loop/FR-378/S2}
- **GIVEN** the same checkout and a scripted coder whose every turn ends blocked
- **WHEN** the rehearsal runs
- **THEN** it fails naming the outcome `waiting`, and the database holds no row under the scratch directory and no `waiting` task run

#### Scenario: a scratch root is refused outside the sandbox {#coding-loop/FR-378/S3}
- **GIVEN** the root `/tmp/lagrange-rehearsal-7/product`, and a directory holding the marker
- **WHEN** a loop and an event are created for each outside the sandbox, then a loop inside it
- **THEN** the first two are refused naming a rehearsal's scratch repository, the third is created and gone after the sandbox, and a loop of an ordinary root is created

### Requirement: `coding-loop/FR-379` - one command removes the rows rehearsals left

`mix lagrange.loop gc --rehearsals` SHALL remove every loop, task run, event
and inbox item whose repository root is a default scratch path
`lagrange-rehearsal-<n>/product` that no longer exists, SHALL keep the rows
of a scratch path that still exists and of every other root, and SHALL
print per kind the number of rows removed, or that there was none.
`--dry-run` SHALL print the same counts as "would remove" and remove
nothing.

#### Scenario: only gone scratch roots are removed {#coding-loop/FR-379/S1}
- **GIVEN** a loop, a waiting task run, an event and an item for each of a gone scratch path, an existing scratch path and an ordinary root
- **WHEN** `gc --rehearsals --dry-run`, then `gc --rehearsals` twice, run
- **THEN** the dry run removes nothing and prints "would remove 1 task_run rows of rehearsals", the first run removes the four rows of the gone path and prints "removed 1 loop rows of rehearsals", the other roots keep their four rows each, and the second run prints "no rehearsal rows to remove"
