## ADDED Requirements

### Requirement: `coding-loop/FR-453` - a model call weighs its tokens by their price share

A model call's weighted tokens SHALL be its input, cache-creation,
cache-read and output tokens, each times its weight in `loop: [budget:
[weights:]]` (default `input: 1.0, cache_creation: 1.25, cache_read:
0.1, output: 5.0`, the weights of `coding-loop/FR-060`), summed and
rounded to an integer. Each coder and reviewer `turn` event SHALL record
`weighted`, the sum over the turn's calls, beside the four counts, and
each `closed` event the sum over the task's turns. A figure that reads
a `turn` event without `weighted` SHALL weigh its four counts with the
default weights. The per-call wall at `session_tokens` SHALL read a
call's context, its input, cache-creation and cache-read tokens,
unweighted.

#### Scenario: one call weighted {#coding-loop/FR-453/S1}
- **GIVEN** default weights and a fake agent whose one call reports 1000 input, 2000 cache-creation, 100000 cache-read and 3000 output tokens, and a closing note
- **WHEN** a coder turn runs
- **THEN** its `turn` event holds the four counts and `weighted` 28500, and the task's `closed` event holds `weighted` 28500

#### Scenario: weights from the config {#coding-loop/FR-453/S2}
- **GIVEN** `budget: [weights: [input: 1.0, cache_creation: 2.0, cache_read: 0.05, output: 5.0]]` and the call of S1
- **WHEN** a coder turn runs
- **THEN** its `turn` event holds `weighted` 25000

#### Scenario: the context wall reads the context unweighted {#coding-loop/FR-453/S3}
- **GIVEN** default settings, `repairs: 0`, and a fake agent whose first call reports 2 input, 20000 cache-creation and 0 cache-read tokens and whose second call reports 2 input, 1000 cache-creation and 229000 cache-read tokens
- **WHEN** a coder turn runs
- **THEN** the turn halts at its second call and its overflow event has kind `hard`, though the call weighs 24152

## MODIFIED Requirements

### Requirement: `coding-loop/FR-285` - a session's total spend is bounded

A turn SHALL halt once the weighted tokens (`coding-loop/FR-453`) of
its session's calls, each call counted once by `coding-loop/FR-376`,
sum to `session_spend` (default 18) times `session_tokens`. Unless
`coding-loop/FR-377` continues the task, the task SHALL park `blocked`
with an ask that names the sum and the cap.

#### Scenario: a session over its total {#coding-loop/FR-285/S1}
- **GIVEN** `session_tokens: 100000`, `session_spend: 2` and `repairs: 0`
- **WHEN** a turn's calls of 90000 input tokens each sum past 200000
- **THEN** the turn halts at its third call and the run parks blocked naming the total and 200000

#### Scenario: a long healthy session passes {#coding-loop/FR-285/S2}
- **GIVEN** default settings and a fake agent of 200 calls, call k reporting 2 input, 700 cache-creation, 20000 + 700 x (k - 1) cache-read and 100 output tokens, with a closing note
- **WHEN** a coder turn runs
- **THEN** the turn is not halted, the task closes, and its `turn` event holds `weighted` 2068400 and `turn_peak` 160002, though its calls' contexts sum to 18070400

#### Scenario: a runaway session halts {#coding-loop/FR-285/S3}
- **GIVEN** default settings and a fake agent of 400 calls that writes no file, each call reporting 2 input, 400 cache-creation, 100000 cache-read and 100 output tokens
- **WHEN** a coder turn runs
- **THEN** the turn halts at its 360th call, its overflow event has kind `total` and outcome `blocked`, and the ask names 3960720 and 3960000

### Requirement: `coding-loop/FR-282` - every end of a task counts, and a change that spends without closing a task is held

The stream breaker SHALL count each task run once in its window, SHALL
count every verdict and harness fault besides converged tasks, and SHALL
read a change without `stream:` as its own stream. When the turns of a
change weighed more than `change_spend` (default 72) times
`session_tokens` in weighted tokens (`coding-loop/FR-453`) since its
last closed task, landing or the last lift of its hold, the loop SHALL
place the hold `change:<id>`, open one alert, and start no turn of the
change until `mix lagrange.loop resume --change NAME` lifts it.

#### Scenario: ten parks of one task in ten runs {#coding-loop/FR-282/S1}
- **GIVEN** a change without `stream:` whose task `plan` parked in ten task runs
- **WHEN** the watch ticks
- **THEN** the change's stream is held naming its parked share

#### Scenario: a change over its spend {#coding-loop/FR-282/S2}
- **GIVEN** `session_tokens: 220000`, `change_spend: 3` and turns of change C that weighed 700000 tokens since its last closed task
- **WHEN** the watch ticks and a loop of C reaches its next turn
- **THEN** the hold `change:C` stands with one alert naming 700000 and 660000, the tick does not start C, and the loop parks C's task without a turn

#### Scenario: cache re-reads do not hold a change {#coding-loop/FR-282/S3}
- **GIVEN** default settings and turns of change C that read 120000000 cache tokens, created 1000000 and wrote 200000 output tokens since its last closed task
- **WHEN** the watch ticks
- **THEN** no hold `change:C` stands and the tick starts C, its turns weighing 14250000 of 15840000

#### Scenario: a change over its weighted spend {#coding-loop/FR-282/S4}
- **GIVEN** default settings and turns of change C that read 130000000 cache tokens, created 1200000 and wrote 300000 output tokens since its last closed task
- **WHEN** the watch ticks
- **THEN** the hold `change:C` stands with one alert naming 16000000 and 15840000

### Requirement: `coding-loop/FR-376` - the spend cap counts each call once

The session spend of `coding-loop/FR-285` SHALL count each model call
once, however many stream events that call emits, so the calls that
halt a turn are the calls its turn event reports. A call SHALL be
identified by its message id together with its input, cache-creation
and cache-read tokens: the events of one call share all four, and a
later call that reuses the message id, as the agent CLI does within a
turn, carries other figures and SHALL count as a call of its own. The
turn's figures, its peak and the spend counter SHALL read calls by this
one identity. A turn halted by the cap SHALL record its overflow with
the kind `total`, and its ask SHALL name the sum and the cap.

#### Scenario: a call of several events counts once {#coding-loop/FR-376/S1}
- **GIVEN** `session_tokens: 100000`, `session_spend: 2`, `repairs: 0`, and a fake agent whose calls each have 90000 input tokens and emit three assistant events with one message id
- **WHEN** a coder turn runs
- **THEN** the turn halts at its third call, not its first, and the run parks blocked with an ask naming 270000 and 200000 and an overflow event of kind `total`

#### Scenario: under the cap {#coding-loop/FR-376/S2}
- **GIVEN** the settings of S1 and a fake agent with two calls of 90000 input tokens, each emitting three events, and a closing note
- **WHEN** a coder turn runs
- **THEN** the turn is not halted and the task closes

#### Scenario: a reused message id is two calls {#coding-loop/FR-376/S3}
- **GIVEN** a stream fixture of the probe sequence: two assistant events of message id `msg_011Ch2u8` with input 2, cache creation 12545 and cache read 11382, two user tool results, then an assistant event of the same id with input 2, cache creation 234 and cache read 23927
- **WHEN** the stream's calls and figures are read
- **THEN** there are two calls with contexts 23929 and 24163, the figures sum cache creation 12779 and cache read 35309, the peak is 24163, and the events give two call keys

#### Scenario: reused ids count against the cap {#coding-loop/FR-376/S4}
- **GIVEN** the settings of S1 and a fake agent whose calls all carry one message id, with 80000, 85000, 90000 and 95000 input tokens, each emitting two events
- **WHEN** a coder turn runs
- **THEN** the turn halts at its third call, its turn event's input is 255000, and its overflow event has kind `total` and outcome `blocked`

#### Scenario: a halted turn peaks at the context that halted it {#coding-loop/FR-376/S5}
- **GIVEN** `session_tokens: 220000`, `repairs: 0`, and a fake agent whose calls all carry one message id, with contexts 100000, 150000, 230000 and 240000
- **WHEN** a coder turn runs
- **THEN** the turn halts at its third call, its turn event's peak is 230000 and its input 480000, and its overflow event has kind `hard`

#### Scenario: output grows within a call {#coding-loop/FR-376/S6}
- **GIVEN** default weights and a fake agent whose one call has three events of one message id, each with input 1000, cache creation 2000 and cache read 100000, and output 10, 40 and 120, and a closing note
- **WHEN** a coder turn runs
- **THEN** the call counts once with output 120, not 170 and not 10, and the turn event holds output 120 and `weighted` 14100

### Requirement: `coding-loop/FR-377` - a note-less halt at a wall continues while its session moves the tree

When a coder turn halts at its context budget or at its session spend
(`coding-loop/FR-285`) without a closing note, the run SHALL continue
the task in a fresh session from the kept tree with the handoff,
recording the overflow outcome `continue`, while the task has continued
fewer than `repairs` times in the run and the kept tree differs from
the tree the halted session started from: the task's tree when it
started, or the kept tree the last continue restored. A commit and a
changed diff both count. Halts at either wall share the one count. The
kept tree's blocking findings SHALL NOT decide it. When the session
moved no line or the continues are used up, a halt at the context
budget SHALL park with the outcome `choose` and its ask, and a halt at
the session spend SHALL park `blocked` with the ask of
`coding-loop/FR-285`. A prompt that starts over the budget SHALL park
blocked as before.

#### Scenario: the first halt continues {#coding-loop/FR-377/S1}
- **GIVEN** a fake agent whose first turn on task 1.1 edits a file and halts at the context budget with no note, and whose second turn closes 1.1 with a passing check
- **WHEN** the loop runs 1.1
- **THEN** the overflow event's outcome is `continue`, the second turn starts in a new session with the first turn's edit in its tree, and 1.1 closes

#### Scenario: the second halt asks {#coding-loop/FR-377/S2}
- **GIVEN** `repairs: 1`, a `change_spend` that does not hold the change, and a fake agent whose turns on task 1.1 each edit a file and halt at the context budget with no note
- **WHEN** the loop runs 1.1
- **THEN** the first overflow event's outcome is `continue`, the second is `choose`, the run parks waiting with the choose ask, and no third turn runs; with `repairs: 2` two continue, the third is `choose`, and no fourth turn runs

#### Scenario: a session that moved no line asks {#coding-loop/FR-377/S3}
- **GIVEN** a fake agent whose first turn on task 1.1 halts at the context budget with no note and writes no file
- **WHEN** the loop runs 1.1
- **THEN** the overflow event's outcome is `choose`, its reason says the session moved no line, and no second turn runs

#### Scenario: blocking findings do not stop the continue {#coding-loop/FR-377/S4}
- **GIVEN** `repairs: 1`, a check that reports three blocking findings, and a fake agent whose first turn on task 1.1 edits a file and halts at the context budget with no note
- **WHEN** the loop runs 1.1
- **THEN** the first overflow event's outcome is `continue` and a second turn starts in a new session

#### Scenario: a spend halt that moved the tree continues {#coding-loop/FR-377/S5}
- **GIVEN** `session_tokens: 100000`, `session_spend: 2`, `repairs: 1`, and a fake agent whose first turn on task 1.1 edits a file and halts at the session spend with no note, and whose second turn closes 1.1 with a passing check
- **WHEN** the loop runs 1.1
- **THEN** the first overflow event has kind `total` and outcome `continue`, the second turn starts in a new session whose spend starts at 0, and 1.1 closes

#### Scenario: a spend halt that moved no line parks blocked {#coding-loop/FR-377/S6}
- **GIVEN** the settings of S5 and a fake agent whose first turn on task 1.1 halts at the session spend with no note and writes no file
- **WHEN** the loop runs 1.1
- **THEN** the overflow event has kind `total` and outcome `blocked`, the run parks blocked with an ask naming the sum and 200000, and no second turn runs

### Requirement: `coding-loop/FR-236` - a loop run prints a line per phase

`Lagrange.Loop.Runner.run/3` SHALL take a `progress:` function of one
argument and, when given, SHALL call it with one short line for each of: a
task started (its id and its title cut to 60 characters), a coder session
started or resumed, a coder turn ended (its weighted tokens of
`coding-loop/FR-453` and its peak context, or unknown when the CLI
reported none), a check passed or failed (the findings count), a task
ticked, a task overflowed, a task parked with its ask, stalled or refused,
a harness fault, and the loop ended with its outcome and exit code. Each line
SHALL come from the event the runner records for that phase. Without the
function the runner SHALL print nothing. `mix lagrange.loop run` SHALL pass
`Mix.shell().info/1`.

#### Scenario: a converging run {#coding-loop/FR-236/S1}
- **GIVEN** a task whose first turn fails the check and whose second passes it
- **WHEN** the loop runs with a `progress:` function
- **THEN** it receives the task line with its title cut to 60 characters, the session line, a turn line, `check failed: 1 findings`, `check passed`, the ticked line and last `loop ended: converged, exit 0`

#### Scenario: a parked task {#coding-loop/FR-236/S2}
- **GIVEN** a task whose closing note is blocked
- **WHEN** the loop runs with a `progress:` function
- **THEN** it receives the overflow line, the parked line with the ask, and last `loop ended: waiting, exit 10`

#### Scenario: no function, no output {#coding-loop/FR-236/S3}
- **WHEN** the loop runs with no `progress:` function
- **THEN** it prints nothing

#### Scenario: a cache-heavy turn's line {#coding-loop/FR-236/S4}
- **GIVEN** a coder `turn` event with input 400, cache creation 140000, cache read 17930000, output 20000, `weighted` 2068400 and `turn_peak` 160002
- **WHEN** its progress line is made
- **THEN** the line is `  coder turn ended: 2068400 weighted tokens, peak context 160002`

#### Scenario: a turn event recorded before the weights {#coding-loop/FR-236/S5}
- **GIVEN** a coder `turn` event with input 1000, cache creation 2000, cache read 100000, output 3000, `turn_peak` 103000 and no `weighted`
- **WHEN** its progress line is made
- **THEN** the line is `  coder turn ended: 28500 weighted tokens, peak context 103000`

## RENAMED Requirements

- FROM: `### Requirement: `coding-loop/FR-377` - a note-less halt at the context budget continues while its session moves the tree`
- TO: `### Requirement: `coding-loop/FR-377` - a note-less halt at a wall continues while its session moves the tree`
