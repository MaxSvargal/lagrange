## ADDED Requirements

### Requirement: `coding-loop/FR-12461` - the steward says why lanes did not land

After each landing the steward's hand-back landing (`coding-loop/FR-12438`) SHALL write the time, the lanes, the exit
status and the output of the landing to `last-landing-REPO.log` in the lane reports directory, REPO the name of the
steward's checkout, readable by every account and holding at most the last 256 KB of the output. A lane left for the
next pass SHALL be noted beside it with the time it was first left for later, until it lands, is refused or is gone.
Once a lane has waited so for over an hour, the pass SHALL open one orchestrator item `lane_land_later` that names the lanes, how long the first has waited, the last lines of the
output and the log's path; the item SHALL be closed once no lane waits over the hour.

#### Scenario: the output stays readable {#coding-loop/FR-12461/S1}
- **GIVEN** a done lane whose landing prints a long red and exits 1
- **WHEN** the steward's pass ends
- **THEN** `last-landing-REPO.log` holds the lane, the exit status and the end of the output in at most 256 KB, and the item of the refusal names the file

#### Scenario: a lane left for later for over an hour is asked about once {#coding-loop/FR-12461/S2}
- **GIVEN** a done lane the host has had no room for
- **WHEN** a pass leaves it for later, another does so over an hour later, and a third lands it
- **THEN** the first opens nothing, the second opens `lane_land_later` naming the lane and the log, and the third closes it

### Requirement: `coding-loop/FR-12462` - a task that opens with a person tag is a person's

A task whose text starts with `[person]` or `[человек]`, in any case and after any leading `(...)` note or `{key: value}`
marker, SHALL be a person's: the loop's plan SHALL skip it as attended before a coder starts, and the person queue SHALL
list it as it lists an `(attended)` task. The tag anywhere else in the text SHALL change nothing.

#### Scenario: the plan skips a tagged task {#coding-loop/FR-12462/S1}
- **GIVEN** a change with the open tasks `1.1 Build it`, `1.2 [человек] Put the key in place`, `1.3 (from 109 6.1) {person: owner} [Person] Agree` and `1.4 Print [person] in the header`
- **WHEN** the loop picks its tasks
- **THEN** it takes 1.1 and 1.4 and skips 1.2 and 1.3 as attended

#### Scenario: the person queue lists it {#coding-loop/FR-12462/S2}
- **GIVEN** an approved change with the open task `1.2 [человек] Put the key in place`
- **WHEN** the person queue is read
- **THEN** it holds one item for the task

### Requirement: `coding-loop/FR-12463` - a seat has no more places than warm slots

The lanes of a seat (`coding-loop/FR-561`), whatever setting they come from, SHALL be at most the size of the warm-slot
pool of its host profile (`coding-loop/FR-447`), so its target and its idle places name only places a run can take. A
profile with no pool SHALL leave the lanes as they are.

#### Scenario: idle places stop at the pool {#coding-loop/FR-12463/S1}
- **GIVEN** a host profile with 40 lanes and 2 slots and no running loop
- **WHEN** the watch records its tick
- **THEN** the tick has 2 lanes and 2 idle places; with 0 slots it has 40
