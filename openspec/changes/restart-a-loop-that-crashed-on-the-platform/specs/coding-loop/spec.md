## ADDED Requirements

### Requirement: `coding-loop/FR-324` - a crash has a class, platform or change

`Watch.guarded/5` SHALL record, with the `crashed` event and on the loop,
a `class`. The class SHALL be `platform` when the exception is an
`UndefinedFunctionError`, a `FunctionClauseError` or a `:badfun` error whose
first stacktrace frame is a module of the Lagrange packages, when the run's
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
