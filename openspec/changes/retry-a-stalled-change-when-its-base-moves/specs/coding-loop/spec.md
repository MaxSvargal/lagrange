## ADDED Requirements

### Requirement: `coding-loop/FR-476` - a stalled change starts again once its base moved, after a cool-down, a bounded number of times

When the newest code loop of an approved change, refused and orphaned
loops aside, ended `stalled`, the watch SHALL NOT count the change as
finished for `coding-loop/FR-015` once three conditions hold: the base
commit the watch reads contains the stall's base and differs from it, or
the tree of the change's directory at that commit differs from its tree
at the stall's base; `loop: [health: [stall_cooldown_minutes:]]` (default
30) have passed since the stall; and fewer than `loop: [health:
[stall_retries:]]` (default 2) loops of the change were started again
after a stall with the same task and finding as this one
(`coding-loop/FR-478`). The stall's base SHALL be the base commit the
stalled loop's branch contained when it stalled, recorded with the stall,
or the loop's start commit for a stall recorded without one. A start this
rule allows SHALL pass the same pause, claims, holds, limits and locks as
any start, and its start event SHALL name the stalled loop and the
retry's number. Each setting SHALL be a whole number of 0 or more, and
loading another value SHALL fail naming the key. See design.md D1 to D5.

#### Scenario: the base moved past the stall and the cool-down passed {#coding-loop/FR-476/S1}
- **GIVEN** approved change C whose only code loop L stalled on task 2.1 at base commit A 40 minutes ago, the watch reading main at B where B contains A, and the defaults
- **WHEN** the watch ticks
- **THEN** a new loop of C starts from L's branch and its start event names L and retry 1 of 2

#### Scenario: the base has not moved {#coding-loop/FR-476/S2}
- **GIVEN** the same stall, the watch reading main at A, and C's directory unchanged
- **WHEN** the watch ticks
- **THEN** no loop of C starts and C waits with "retries when main moves past" and A's short sha

#### Scenario: the base moved inside the cool-down {#coding-loop/FR-476/S3}
- **GIVEN** the same stall 10 minutes ago and the watch reading main at B containing A
- **WHEN** the watch ticks
- **THEN** no loop of C starts and C waits with "retries at" and the time 30 minutes after the stall

#### Scenario: a rewritten base with a changed change directory {#coding-loop/FR-476/S4}
- **GIVEN** the stall 40 minutes ago at A, the watch reading main at B that does not contain A, and C's directory tree at B differing from its tree at A
- **WHEN** the watch ticks
- **THEN** a new loop of C starts as in S1

#### Scenario: a setting that is not a whole number {#coding-loop/FR-476/S5}
- **GIVEN** a `.gatehouse.exs` with `loop: [health: [stall_retries: -1]]`
- **WHEN** the loop config loads
- **THEN** loading fails and the message names `stall_retries`

### Requirement: `coding-loop/FR-477` - the retried loop's first turn carries the stall's finding

The first coder turn on the stalled task of a loop started by
`coding-loop/FR-476` SHALL carry a section that names the stalled loop's
short id, the task, the stall's finding as recorded and the move from the
stall's base to the commit the watch read. No later turn of that task and
no turn of another task SHALL carry it. The loop SHALL start from the
stalled loop's branch when that branch exists, and from the base
otherwise.

#### Scenario: the finding reaches the coder {#coding-loop/FR-477/S1}
- **GIVEN** loop L of C stalled on task 2.1 with finding "gate red: shard consolidation race" at base A, and the watch starting C again at B
- **WHEN** the new loop's first coder turn on 2.1 is built
- **THEN** its prompt holds one earlier-stall section naming L, 2.1, the finding and A and B, and its second turn holds none

#### Scenario: the stalled branch is gone {#coding-loop/FR-477/S2}
- **GIVEN** the same stall and L's branch deleted
- **WHEN** the watch starts C again
- **THEN** the loop's branch is cut from the base and its first turn still carries the section

### Requirement: `coding-loop/FR-478` - a stall repeated after its retries asks a person once

The count of `coding-loop/FR-476` SHALL take the newest code loops of the
change, refused and orphaned ones aside, that ended `stalled` on the same
task with the same finding, ids and numbers aside as asks fold under
`coding-loop/FR-313`; a stall on another task or with another finding
SHALL start a new count. When that count exceeds `stall_retries`, the
watch SHALL NOT start the change again until the base moves past the newest
stall's base (`coding-loop/FR-570`) and SHALL keep one inbox item
addressed to the person, opened through the alert path that runs
`on_wait` once, naming the change, the task, the count, the first line of
the finding and the command `mix lagrange.loop run CHANGE --from RUN`.
The item SHALL close once the change is no longer approved on the base or
a new loop of it starts. See design.md D6 and D7.

#### Scenario: the same stall after two retries {#coding-loop/FR-478/S1}
- **GIVEN** change C whose three newest code loops stalled on task 2.1 with findings that differ only in a sha, and `stall_retries: 2`
- **WHEN** the watch ticks twice with main moved past every stall but the newest
- **THEN** no loop of C starts, one open item for the person names C, 2.1, the count 3 and the run command, and `on_wait` ran once

#### Scenario: a stall on another task is a new count {#coding-loop/FR-478/S2}
- **GIVEN** change C whose loop stalled on 2.1, was retried, and whose retry stalled on 3.1
- **WHEN** the watch ticks with main moved past the second stall and the cool-down passed
- **THEN** a loop of C starts and its start event names retry 1 of 2

#### Scenario: no retries asks at the first stall {#coding-loop/FR-478/S3}
- **GIVEN** `stall_retries: 0` and change C whose only loop stalled
- **WHEN** the watch ticks
- **THEN** no loop of C starts and one item for the person names C

#### Scenario: a run by hand closes the ask {#coding-loop/FR-478/S4}
- **GIVEN** the item of S1 and a new loop of C started with `mix lagrange.loop run C --from RUN`
- **WHEN** the watch ticks
- **THEN** the item is closed

### Requirement: `coding-loop/FR-479` - a stalled change's wait line names what it waits for

The wait line of a change held by `coding-loop/FR-476` or
`coding-loop/FR-478`, and the blocker text of each change waiting on it
through `depends_on`, SHALL name the stalled loop's short id and which of
three cases holds: "stalled; retries when BASE moves past SHORT (retry N
of M)" while the base has not moved, "stalled; retries at TIME (retry N of
M)" while the cool-down runs, and "stalled M of M; asks a person" once the
stall is final, where BASE is the watch's base ref, SHORT the stall's base,
N the next retry's number and M `stall_retries`.

#### Scenario: the three cases and a dependant {#coding-loop/FR-479/S1}
- **GIVEN** approved changes C1 waiting for a base move, C2 inside its cool-down and C3 final, `stall_retries: 2`, and approved change D depending on C1
- **WHEN** the watch ticks
- **THEN** C1 waits with "stalled; retries when main moves past" and its short sha and "(retry 1 of 2)", C2 with "stalled; retries at", C3 with "stalled 2 of 2; asks a person", and D's line names C1 with C1's case
