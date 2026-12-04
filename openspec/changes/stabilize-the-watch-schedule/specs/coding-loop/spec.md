## ADDED Requirements

### Requirement: `coding-loop/FR-2012` - the watch neither picks a parked loop's change nor prints an unchanged wait

The watch SHALL NOT pick as a start candidate a change that a `waiting`
loop holds a key on (`coding-loop/FR-293`); the change SHALL wait with the
reason `held by loop <id> (waiting); it starts once that loop ends`, and
the other changes of its line SHALL be fitted without it. Each tick of
`mix lagrange.loop watch` SHALL print one summary line with the number of
waiting changes and the number whose reason changed, then one line for
each waiting change that is new or whose reason changed since the
previous tick, then the count of changes that no longer wait.

#### Scenario: a parked change is not started {#coding-loop/FR-2012/S1}
- **GIVEN** approved change C held by loop A, `waiting` on the ask "which sku?"
- **WHEN** the watch ticks
- **THEN** it starts no loop of C, records no `start_refused` event, and C waits naming A

#### Scenario: an unchanged wait is printed once {#coding-loop/FR-2012/S2}
- **GIVEN** a tick where A waits on x, B on y and D on z
- **WHEN** the next tick has A on x, B on w and E on v
- **THEN** its output reads `waiting 3, 2 changed`, names B and E and not A, and says 1 no longer waits

### Requirement: `coding-loop/FR-2013` - one loop takes one slot

The watch SHALL fit the loops it starts in a tick, one per line however
many changes the line holds, to the free slots of the pool
(`coding-loop/FR-588`); the changes of each line past the free slots SHALL
wait with the reason `no free slot of <pool>`. A slot whose directory is
gone and that has no owner SHALL count as free, and taking it SHALL make
the worktree again.

#### Scenario: a line takes one slot {#coding-loop/FR-2013/S1}
- **GIVEN** a pool with one free slot, changes A and B of one app and line room for both, and change C of another app
- **WHEN** the watch decides
- **THEN** it starts the line A, B and C waits with `no free slot of` the pool

#### Scenario: a removed slot is made again {#coding-loop/FR-2013/S2}
- **GIVEN** a pool of 3 whose slot 2 directory was removed and has no owner file
- **WHEN** a loop takes a slot while slot 1 is held
- **THEN** it takes slot 2 and slot 2 is a worktree of the repository again

### Requirement: `coding-loop/FR-2014` - a host fault retries by rule

A crash whose error comes from the loop database (`Postgrex.Error`,
`DBConnection`) SHALL be of class `platform` (`coding-loop/FR-324`). When
a change's newest code loops, back to the first that ended otherwise,
hold a platform crash, the watch SHALL start it again under the backoff
and the limit of `coding-loop/FR-325`, counting only those loops, even
when an older loop of it failed on its merits. A failed change whose
failure names a file or step that a later base commit changed SHALL be
retried once on that commit (`coding-loop/FR-665`). Only a failure of
class `change` past its retries SHALL wait on a person.

#### Scenario: a platform crash after a failure on merits starts again {#coding-loop/FR-2014/S1}
- **GIVEN** change C whose first loop failed on its merits and whose retry ended in a platform crash
- **WHEN** the watch ticks before and after the backoff
- **THEN** C waits naming the platform crash, then starts

#### Scenario: a loop-database error is the platform's {#coding-loop/FR-2014/S2}
- **WHEN** a run ends with an error whose text holds `(Postgrex.Error) ERROR 57014 (query_canceled)`
- **THEN** its crash class is `platform`

### Requirement: `coding-loop/FR-2015` - shared pages and package paths do not serialize unrelated changes

A path that the product's settings name append-only (by default
`docs/agents/measurements.md` and `docs/measurements/`) SHALL take no
exclusive path lock; two changes that append to it SHALL run at once and
their rows SHALL be merged at land. A path lock on a whole package
directory SHALL be narrowed to the files the change's open tasks name,
when they name any.

#### Scenario: two changes append to one page {#coding-loop/FR-2015/S1}
- **GIVEN** changes A and B whose contracts both name `docs/agents/measurements.md`, A live
- **WHEN** the watch ticks
- **THEN** B starts

#### Scenario: a package lock narrows to the named files {#coding-loop/FR-2015/S2}
- **GIVEN** change A locking `packages/gatehouse` whose open tasks name only `packages/gatehouse/lib/gatehouse/a.ex`, and live change B locking `packages/gatehouse/lib/gatehouse/b.ex`
- **WHEN** the watch ticks
- **THEN** A starts

### Requirement: `coding-loop/FR-2016` - a claim kept at a stop lapses

The watch's own claim on a change, kept when the change's newest loop was
stopped (`coding-loop/FR-397`), SHALL lapse once the stop is older than
`claim_lapse_hours`; the watch SHALL then release it, record a
`claim_lapsed` event with reason `stopped`, and start the change again
from the stopped loop's branch under the usual rules.

#### Scenario: a kept claim lapses {#coding-loop/FR-2016/S1}
- **GIVEN** change C whose loop was stopped longer ago than `claim_lapse_hours`, with the watch's claim kept
- **WHEN** the watch ticks
- **THEN** the claim is released, a `claim_lapsed` event names `stopped`, and C starts from the stopped loop's branch
