## ADDED Requirements

### Requirement: `coding-loop/FR-324` - a crash has a class, platform or change

`Watch.guarded/5` SHALL record, with the `crashed` event and on the loop,
a `class`. The class SHALL be `platform` when the exception is an
`UndefinedFunctionError`, a `FunctionClauseError`, a `KeyError` or a
`:badfun` error whose first stacktrace frame is a module of the Lagrange packages, when the run's
process ended with reason `:killed`, or when the loop's unit ended with
result `oom-kill` or `signal` (`coding-loop/FR-273`). Every other
exception SHALL be class `change`. A crash of class `change` SHALL end the
loop `failed` and the change SHALL stay finished for the watch, as before.

#### Scenario: an undefined loop function is a platform crash {#coding-loop/FR-324/S1}
- **GIVEN** a run that raises `UndefinedFunctionError` for `Lagrange.Loop.Git.start_point/3`
- **WHEN** `Watch.guarded/5` rescues it
- **THEN** the `crashed` event and the loop carry class `platform`

#### Scenario: any other exception is a crash on merits {#coding-loop/FR-324/S2}
- **GIVEN** a run that raises `RuntimeError` "boom"
- **WHEN** `Watch.guarded/5` rescues it
- **THEN** the class is `change`, the loop is `failed`, and the next tick says the watch does not start the change again

#### Scenario: a missing key in a loop module is a platform crash {#coding-loop/FR-324/S3}
- **GIVEN** a run that raises `KeyError` for key `:proofs` with first frame `Lagrange.Loop.Preflight.shared/2`
- **WHEN** `Watch.guarded/5` rescues it
- **THEN** the `crashed` event and the loop carry class `platform`

### Requirement: `coding-loop/FR-325` - a platform crash is started again on changed code or after a backoff, at most three times

The tick SHALL NOT count a loop that ended `failed` with a `crashed` event
of class `platform` as the change's finished loop while fewer than 3
such loops of the change exist and either the code identity of
`coding-loop/FR-310` differs from the one recorded in the event, or the
backoff has passed: 10 minutes after the crash, doubling for each earlier
platform crash of the change, at most 60 minutes. The next loop SHALL start
from the branch of the newest crashed loop, as for an orphaned change
(`coding-loop/FR-015`), within the usual limits, locks and holds. Until
then the tick SHALL wait with the crash class and the time of the next
try.

#### Scenario: changed code starts it again {#coding-loop/FR-325/S1}
- **GIVEN** a change whose only loop ended `failed` with a `platform` crash recorded under identity A, and the identity now reads B
- **WHEN** the watch ticks
- **THEN** a new loop of the change starts from the crashed loop's branch

#### Scenario: the same code waits for the backoff {#coding-loop/FR-325/S2}
- **GIVEN** the same crash with the identity still A, read 3 minutes after the crash and again 11 minutes after
- **WHEN** the watch ticks at each time
- **THEN** the first tick starts nothing and the wait line names the class and the next try; the second starts the loop

### Requirement: `coding-loop/FR-326` - after the limit the watch asks once and `status` shows the class

When a change has 3 platform crashes and the third is finished, the watch
SHALL open one inbox item addressed to the person that names the change,
the count, the first line of the last error and the command `mix
lagrange.loop run CHANGE --from RUN`, and SHALL NOT open a second for the
same change. `mix lagrange.loop status` SHALL print the class of a crashed
loop after its outcome, as `failed (platform crash)`.

#### Scenario: the third platform crash asks once {#coding-loop/FR-326/S1}
- **GIVEN** a change with three finished loops, each `failed` with a `platform` crash
- **WHEN** the watch ticks twice
- **THEN** no loop starts, exactly one item names the change, the count and the command, and `status` prints `failed (platform crash)` for each loop

### Requirement: `coding-loop/FR-346` - a change left in-progress with no live run is resumed or reported with its dependants

The watch SHALL treat a change as orphaned in progress when its metadata
on the base reads `in-progress`, it is not archived, and it has no live
loop or plan run. Such a change SHALL be startable by the tick as an
approved change is (`coding-loop/FR-015`), under the same limits, locks,
holds and claims, when it has at least one finished code loop and every
finished code loop besides refused ones ended `orphaned` or `failed` with a
`crashed` event of class `platform` (`coding-loop/FR-324`), fewer than 3 of
them; the new loop SHALL start from the branch of the newest of those
loops that still exists, as `coding-loop/FR-015` does, and its start event
SHALL name that branch. For any other orphaned in-progress change (no
loop at all, a loop that ended for another reason, or the limit of 3
reached) the watch SHALL NOT start it, SHALL keep one inbox item for the
orchestrator naming the change, the changes that depend on it and wait,
and the command `mix lagrange.loop run CHANGE --from RUN` (without
`--from` when it has no loop), and SHALL close the item once the change
has a live run or is archived. The wait line of each dependant, and
`mix lagrange.loop status`, SHALL name the orphaned change as the reason,
not only that the dependency is open.

#### Scenario: an in-progress change whose run was killed resumes {#coding-loop/FR-346/S1}
- **GIVEN** change B with status `in-progress` on the base, one code loop whose owner process is gone and whose branch holds B's first closed task, and change C approved with `depends_on: [B]`
- **WHEN** the watch ticks
- **THEN** it starts a loop of B from the old branch, names the branch in the start event, and C waits with a line that names B

#### Scenario: an orphan it will not start is reported with its dependants {#coding-loop/FR-346/S2}
- **GIVEN** change B `in-progress` on the base with no loop at all (or whose only loop ended `failed` with a crash of class `change`), and approved changes C and D depending on B
- **WHEN** the watch ticks twice
- **THEN** it starts no loop of B, exactly one orchestrator inbox item names B, C, D and the `mix lagrange.loop run B` command, and the wait lines of C and D name B as an in-progress change with no live run

#### Scenario: the limit and the end of the item {#coding-loop/FR-346/S3}
- **GIVEN** change B `in-progress` whose three code loops were each orphaned, with an inbox item open for it
- **WHEN** the watch ticks, and then a person runs `mix lagrange.loop run B --from RUN` and the watch ticks again
- **THEN** the first tick starts no loop of B and keeps the one item; after the manual run starts, the next tick closes the item
