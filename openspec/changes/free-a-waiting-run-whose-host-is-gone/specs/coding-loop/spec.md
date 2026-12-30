## ADDED Requirements

### Requirement: `coding-loop/FR-2237` - an answer re-homes a waiting run whose slot root is another host's

When an answer is delivered to a waiting run (`coding-loop/FR-005`,
`coding-loop/FR-462`) whose loop's recorded worktree does not exist on this
host and does not lie in this host's slot pool directory, the answer SHALL
NOT add a worktree at the recorded path (`coding-loop/FR-375`). When the run's
kept work is in this repository (its kept ref, or its branch when it kept no
ref), the answer SHALL take a slot of this host's pool as `coding-loop/FR-587`
takes one, record the old path as `rehomed_from` on the `worktree_restored`
event, and deliver the answer there. When the kept work is not in this
repository, the answer SHALL end the run `abandoned` with a reason naming the
recorded path, the slot root and the missing ref, close the run's open ask,
record an `abandoned` event, and settle the loop (`coding-loop/FR-293`), which
gives its keys back, so the change can start again. A host with no slot pool
SHALL keep `coding-loop/FR-375`.

#### Scenario: a run parked on a retired host is answered here {#coding-loop/FR-2237/S1}
- **GIVEN** a waiting run whose loop records the worktree `/nonexistent-retired-host/_loop/slots/repo-0000/1`, its branch and kept ref in this repository, and a pool of one free slot on this host
- **WHEN** the answer is delivered
- **THEN** the turn runs in the pool's slot on the run's branch with the kept diff restored, the loop records that slot as its worktree, and `worktree_restored` holds `rehomed_from` with the old path

#### Scenario: a run whose kept work is gone too is abandoned {#coding-loop/FR-2237/S2}
- **GIVEN** the waiting run of S1 whose kept ref is not in this repository
- **WHEN** the answer is delivered
- **THEN** no turn runs, the answer returns `abandoned`, the run is `abandoned` with the reason naming the old path and the ref, its ask item is closed, its loop is `abandoned` and holds no key

### Requirement: `coding-loop/FR-2239` - `stop --release` frees a loop that ended waiting

`mix lagrange.loop stop --loop ID --release [--reason TEXT] [--by WHO]`
SHALL, when `ID` names exactly one loop of this repository and that loop
ended `waiting`, end each waiting run of the loop `abandoned` with the reason
`answered by stop by WHO[: TEXT]`, close each run's open ask, and then do what
`coding-loop/FR-395` does after the unit stopped: finish the loop `stopped`,
give its keys back, record its `loop_ended` and `intervention` events, place
the `--hold` when given and drop the claim. No unit is stopped. Without
`--release` the command SHALL keep refusing a loop that ended, changing nothing
(`coding-loop/FR-395/S4`).

#### Scenario: a loop that ended waiting is released {#coding-loop/FR-2239/S1}
- **GIVEN** a loop that ended `waiting` with one waiting run and its open ask
- **WHEN** `stop --loop <id> --release --reason "host retired"` runs
- **THEN** it exits 0, the loop is `stopped` and holds no key, the run is `abandoned` with `answered by stop by person: host retired`, its ask item is closed and one `intervention` event with the command `stop` is recorded

#### Scenario: without `--release` nothing changes {#coding-loop/FR-2239/S2}
- **GIVEN** the loop of S1
- **WHEN** `stop --loop <id>` runs
- **THEN** it exits 1 saying the loop already ended `waiting`, the run still waits and the loop keeps its keys

### Requirement: `coding-loop/FR-12424` - the watch ends a waiting run whose host and kept work are gone

At each tick the watch SHALL end `abandoned` each run that has waited for
more than 7 days, whose loop's worktree parent directory does not exist on
this host and whose kept work is not in the repository, with the reason
`its host is gone: PATH is not here and neither is its kept work`; it SHALL
close the run's ask and settle its loop as `coding-loop/FR-2237` does. A run
of another checkout SHALL end so when that checkout is not on this host and
recorded no event for 7 days. A directory the watch may not read counts as
present. A run whose kept work is here SHALL keep waiting for its answer.

#### Scenario: a week-old run of a gone host ends at a tick {#coding-loop/FR-12424/S1}
- **GIVEN** a waiting run whose loop's worktree lay under a directory this host lacks and whose kept ref is not in the repository
- **WHEN** the watch ticks 6 days and then 8 days after the run began
- **THEN** the run still waits after the first tick, and after the second it is `abandoned` with a reason naming the path, its ask is closed, and its loop is `abandoned` and holds no key

#### Scenario: kept work that is here keeps the run {#coding-loop/FR-12424/S2}
- **GIVEN** the waiting run of S1 whose kept ref is in the repository
- **WHEN** the watch looks for gone hosts 30 days later
- **THEN** the run still waits

#### Scenario: a checkout this host lacks {#coding-loop/FR-12424/S3}
- **GIVEN** a run that has waited 9 days in a checkout this host lacks, which recorded an event today
- **WHEN** the watch looks for gone hosts now and again 8 days later
- **THEN** the run waits after the first look and is ended, its ask closed, after the second
