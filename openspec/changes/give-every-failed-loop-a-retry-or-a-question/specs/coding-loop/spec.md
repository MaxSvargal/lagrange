## ADDED Requirements

### Requirement: `coding-loop/FR-570` - every failed loop is retried for a transient cause or parked with a question

At the first tick after a loop ends `failed` that no rule of
`coding-loop/FR-273`, `coding-loop/FR-325`, `coding-loop/FR-385` or
`coding-loop/FR-476` takes, the watch SHALL give the loop one class from its
recorded events: `transient` when it ended on an OOM kill or a signal, a turn
or unit timeout, a harness fault, a gate that ended on the environment or on
load, a preflight refusal with exit 75, or a fault the platform attributes to
the host (`coding-loop/FR-499`); `merits` otherwise. A `transient` loop SHALL
start again from its branch, under the usual limits, claims and holds, after a
backoff of 10 minutes that doubles with each retry up to 60 minutes, at most
`health: [failed_retries:]` times (default 2) per change and class. A `merits`
loop, or a `transient` one past its retries, SHALL be parked with one inbox
item addressed to the orchestrator that names the change, the class, the
first line of the last error, the changes waiting on it, and a recommended
answer: `mix lagrange.loop run CHANGE --from RUN` for `transient`, an SCR or a
task edit for `merits`. A failed loop SHALL never be left with neither a
pending retry nor an open item. A change whose newest loop ended `failed` or
`stalled` past its retries (`coding-loop/FR-665`, `coding-loop/FR-478`) SHALL
keep its item and SHALL start again from that loop's branch once the base
moves past that loop's commit (a pin raise moves it too), with no hand-back
(`coding-loop/FR-609`), under the ceiling below. Over every path that starts
a change whose newest loop ended `failed` or `stalled` (this rule, `coding-loop/FR-273`,
`coding-loop/FR-325`, `coding-loop/FR-385`, `coding-loop/FR-476` and a
tick's fresh start of an approved change), the watch SHALL start at most
`failed_retries` plus one loops of that change in any 24 hours; past that
ceiling it SHALL start none of them by any path, and SHALL park the change
with the one item above, naming the count, until the item is answered.

#### Scenario: a timed-out turn is retried after its backoff {#coding-loop/FR-570/S1}
- **GIVEN** change `c` whose loop ended `failed` with a `harness_fault` event whose reason is a turn timeout and no hold, and `failed_retries` 2
- **WHEN** the watch ticks at once and again 11 minutes later
- **THEN** the first tick starts nothing and the second starts `c` from the failed loop's branch, recording retry 1 of 2 with the class `transient`

#### Scenario: a crash on merits asks once {#coding-loop/FR-570/S2}
- **GIVEN** change `d` whose loop ended `failed` with a `crashed` event of class `change` and two changes that depend on `d`
- **WHEN** the watch ticks twice
- **THEN** `d` is not started, and one orchestrator item names `d`, the class `merits`, the error's first line and both dependants, and the second tick adds no item

#### Scenario: retries run out and the change is parked {#coding-loop/FR-570/S3}
- **GIVEN** change `e` with two `transient` retries, each ended `failed` on an OOM kill
- **WHEN** the watch ticks after the second retry ends
- **THEN** `e` is not started again and one orchestrator item names `e`, `transient`, the count 2 and the command `mix lagrange.loop run e --from RUN`

#### Scenario: a loop that fails at every start stops at the daily ceiling {#coding-loop/FR-570/S4}
- **GIVEN** change `f` whose every loop ends `failed` within a minute of its start, alternately on a harness fault whose hold lifts at once (`coding-loop/FR-385`) and on an orphaned unit (`coding-loop/FR-273`), and `failed_retries` 2
- **WHEN** the watch ticks every minute for 24 hours
- **THEN** at most 3 loops of `f` start in those 24 hours, and one orchestrator item names `f` and the count 3, and no later tick starts `f` until the item is answered

#### Scenario: a change past its retries comes back on a moved base {#coding-loop/FR-570/S5}
- **GIVEN** change `h` whose three newest loops failed on their merits with `failed_retries: 2`, and change `s` whose three newest loops stalled on one task with one finding with `stall_retries: 2`, all at the base's head
- **WHEN** the watch ticks, then main moves past those loops' commit and the watch ticks again
- **THEN** the first tick starts neither and keeps each one's person item, and the second starts both from their newest loops' branches with no `handed_back` event

### Requirement: `coding-loop/FR-571` - a failed change's wait line and the metrics say what happens next

The wait line of a failed change, in its own entry and in its dependants',
SHALL read `failed (CLASS); retries at TIME (retry N of M)` while a retry is
pending and `failed (CLASS); parked, item ID` once parked, in place of "the
watch does not start it again". `mix lagrange.loop metrics` SHALL show per day
the failed loops by class, the retries that converged, and the failed loops
with neither a pending retry nor an open item, and `status` SHALL print a
`warning:` line when that last count is above 0.

#### Scenario: the wait line names the pending retry {#coding-loop/FR-571/S1}
- **GIVEN** change `c` of `coding-loop/FR-570/S1` between its failure and its retry, and change `f` that depends on `c`
- **WHEN** `mix lagrange.loop status` runs
- **THEN** `c`'s line reads `failed (transient); retries at` the retry time `(retry 1 of 2)` and `f`'s line names `c` with the same words

#### Scenario: an untriaged failure is an alarm {#coding-loop/FR-571/S2}
- **GIVEN** a loop store holding one failed loop with no retry and no open item, as the store holds after a watch from before this change
- **WHEN** `mix lagrange.loop metrics` and `mix lagrange.loop status` run before the next tick
- **THEN** `metrics` shows 1 under untriaged failures and `status` prints one `warning:` line naming the change
