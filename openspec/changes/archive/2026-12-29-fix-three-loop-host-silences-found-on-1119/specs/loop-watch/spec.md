## ADDED Requirements

### Requirement: `coding-loop/FR-589` - a slot wait reads the pool size on each try

The slot wait of `coding-loop/FR-447` SHALL read the pool's size from the
host profile again before each try to take a slot, so that a raised
`slots:` or `lanes:` lets a loop that already waits take a new slot at its
next try without a restart. A lowered size SHALL take no slot above the
new size and SHALL NOT take a slot from the loop that holds it. When the
profile cannot be read, the wait SHALL keep the last size it read and
write one line beginning `warning:` that names the profile and the error,
once per wait.

#### Scenario: a raised size admits a waiting loop {#coding-loop/FR-589/S1}
- **GIVEN** a pool of size 2 with both slots held, a loop waiting for a slot, and then the profile's `slots:` raised to 3
- **WHEN** the wait tries again
- **THEN** the loop takes slot 3 at that try, and the two holders keep their slots

#### Scenario: a lowered size takes nothing above it {#coding-loop/FR-589/S2}
- **GIVEN** a pool of size 3 with slots 1 and 3 held and the profile's `slots:` lowered to 2
- **WHEN** a loop waits for a slot and the holder of slot 3 returns it
- **THEN** the waiting loop takes slot 2, never slot 3, and the holder of slot 1 keeps its slot

#### Scenario: an unreadable profile keeps the last size {#coding-loop/FR-589/S3}
- **GIVEN** a loop waiting on a pool of size 2 and a profile file that no longer parses
- **WHEN** the wait tries three more times
- **THEN** it keeps size 2, takes no slot above it, and writes one `warning:` line naming the profile

### Requirement: `coding-loop/FR-590` - a long slot wait opens one item

A loop that has to wait for a slot SHALL record one `slot_waiting` event
when its wait starts, with the pool's directory, its size and the holder
of each slot, and one `slot_taken` event with the milliseconds it waited
when it takes one. The watch SHALL sum, per change, the slot waits since
the change's last task commit, counting a wait still open up to the tick.
When that sum is over `loop: [health: [slot_wait_minutes:]]` (default 30),
the watch SHALL keep one open item of kind `slot_wait` addressed to the
orchestrator, naming the change, the loop, the pool's size, each slot's
holder and whether that holder is live, and SHALL run `on_wait` once when
it opens it. A later tick SHALL NOT open a second item for the change. The
watch SHALL close the item on the first tick where the change holds a slot
or has no live loop. With `slot_wait_minutes: nil` it SHALL open no such
item.

#### Scenario: no item before the threshold, one after {#coding-loop/FR-590/S1}
- **GIVEN** a loop of change C that has waited 29 minutes for a slot of a full pool of size 2, and `slot_wait_minutes: 30`
- **WHEN** the watch ticks, and ticks again two minutes later
- **THEN** the first tick opens no item, the second opens one `slot_wait` item naming C, size 2 and both holders, `on_wait` runs once, and a third tick opens no second item

#### Scenario: waits add up across restarts {#coding-loop/FR-590/S2}
- **GIVEN** change C with a `slot_waiting` and `slot_taken` pair of 20 minutes, then a new wait open for 15 minutes, and no task commit of C between them
- **WHEN** the watch ticks
- **THEN** it opens one `slot_wait` item for C

#### Scenario: the item closes when a slot is taken {#coding-loop/FR-590/S3}
- **GIVEN** an open `slot_wait` item for change C
- **WHEN** C's loop records `slot_taken` and the watch ticks
- **THEN** the item is closed

### Requirement: `coding-loop/FR-591` - a silent steward opens one item

Each steward pass of `coding-loop/FR-365` and `coding-loop/FR-497`, held
or not, SHALL record one `steward_pass` event in the loop database it
writes, with its start, its end, whether it was a shadow pass, the hold
when it found one, and the count of records it made by outcome. The watch
whose host profile names the steward (`deployment/FR-441`) SHALL open one
item of kind `steward_silent`, addressed to the orchestrator, when the
steward is not held by `coding-loop/FR-516` and its last `steward_pass`
is older than `loop: [health: [steward_silent_minutes:]]` (default six
times the profile's steward period). The watch SHALL judge by the events
alone: a pass that the unit skipped, whatever made `ExecCondition` exit
non-zero, or that failed before its event counts as no pass. The item
SHALL name the time of the last pass, or `never`, the steward's unit, its
last result as `systemctl` reads it and the last
`loop: [health: [tail_lines:]]` lines of its journal, or `unavailable`
with the error. It SHALL run `on_wait` once when it opens the item, open no
second item on later ticks, and close it on the first tick that sees a
newer pass or a hold.

#### Scenario: a skipped unit opens the item {#coding-loop/FR-591/S1}
- **GIVEN** a profile that names the steward with a period of 5 minutes, no hold, a last `steward_pass` 31 minutes old, and a unit whose last result reads `condition` skipped
- **WHEN** the watch ticks, and ticks again
- **THEN** one `steward_silent` item opens naming the last pass time, the unit, its result and the journal tail, `on_wait` runs once, and the second tick opens no second item

#### Scenario: a held steward opens nothing {#coding-loop/FR-591/S2}
- **GIVEN** the same profile and events, and a hold of the repository by `coding-loop/FR-516`
- **WHEN** the watch ticks
- **THEN** no `steward_silent` item opens

#### Scenario: a pass closes the item {#coding-loop/FR-591/S3}
- **GIVEN** an open `steward_silent` item
- **WHEN** a steward pass records `steward_pass` and the watch ticks
- **THEN** the item is closed

#### Scenario: a profile without the steward opens nothing {#coding-loop/FR-591/S4}
- **GIVEN** a profile that does not name the steward and no `steward_pass` event ever
- **WHEN** the watch ticks
- **THEN** no `steward_silent` item opens

### Requirement: `coding-loop/FR-592` - a host behind its source opens one item

The watch SHALL read the converged marker of `deployment/FR-442` and the
commit its source ref points at in the source repository the marker
names. When the source ref is ahead of the marker's commit and the oldest
commit the host lacks is older than `loop: [health: [converge_hours:]]`
(default 24), it SHALL keep one open item of kind `host_behind` addressed
to the orchestrator, naming the marker's commit and time, the source
commit, the count of commits between them, the roles those commits change
(paths under the host roles' directory), and the command that converges
the host. A marker without a commit, written before `deployment/FR-442`,
SHALL count as behind since the marker file's modification time. A source
it cannot read SHALL open no item and write one `warning:` line per
change of the error. The watch SHALL run `on_wait` once when it opens the
item and close it on the first tick where the marker's commit is the
source commit or a descendant of it. With `converge_hours: nil` it SHALL
open no such item.

#### Scenario: a host eight days behind {#coding-loop/FR-592/S1}
- **GIVEN** a marker naming commit A converged 8 days ago, a source `main` at B with 40 commits after A, 3 of them under `roles/loop_host/`, and `converge_hours: 24`
- **WHEN** the watch ticks
- **THEN** one `host_behind` item opens naming A, B, 40 commits, the role `loop_host` and the converge command, and `on_wait` runs once

#### Scenario: a fresh lag opens nothing {#coding-loop/FR-592/S2}
- **GIVEN** a marker naming A and a source `main` at B whose only commit after A is 2 hours old
- **WHEN** the watch ticks
- **THEN** no `host_behind` item opens

#### Scenario: an old marker counts from its file time {#coding-loop/FR-592/S3}
- **GIVEN** a marker file holding only `loop_host`, modified 8 days ago, and a readable source
- **WHEN** the watch ticks
- **THEN** one `host_behind` item opens and says the converged commit is unknown

#### Scenario: a converge closes the item {#coding-loop/FR-592/S4}
- **GIVEN** an open `host_behind` item
- **WHEN** a converge writes a marker naming the source commit and the watch ticks
- **THEN** the item is closed
