## ADDED Requirements

### Requirement: `verification/FR-1127` - every recorded outcome carries one event envelope

Every writer of the gate tooling that records an outcome, a wait or a
cost SHALL also append one event to an events file under the
checkout's common git directory, beside the catch ledger, shared by
every worktree and never committed. An event SHALL be one JSON object
on one line holding `at`, `repo`, `lane`, `change`, `task`, `actor`,
`model`, `effort`, `sha`, `kind` and `source`, with null for a value
not known and the kind's figures under `data`. `actor` SHALL be one of
`person`, `orchestrator`, `subagent`, `loop` and `unknown`. Each
context value SHALL come from its `GATEHOUSE_*` environment variable
first, then from the lane context file in the worktree's private git
directory, then from git, and the event SHALL name the last source used
in `ctx`. A failure to append SHALL NOT change the writer's result, and
the existing ledgers SHALL keep their formats.

#### Scenario: a gate step carries the lane's context {#verification/FR-1127/S1}
- **GIVEN** a fixture worktree on branch `lane/x` whose lane context file names change `x`, task `2.1`, actor `subagent`, model `sonnet` and effort `medium`
- **WHEN** a fixture gate records a failed step through the catch ledger
- **THEN** the catch ledger gains its row in today's format, and the events file gains one `gate_step` event with lane `lane/x`, change `x`, task `2.1`, actor `subagent`, model `sonnet`, effort `medium`, `sha` equal to the worktree's head, `ctx` `lane` and `data.status` `failed`

#### Scenario: the environment wins over the lane file {#verification/FR-1127/S2}
- **GIVEN** the fixture of S1 and `GATEHOUSE_ACTOR=loop` and `GATEHOUSE_TASK=3.1`
- **WHEN** the same step is recorded
- **THEN** the event has actor `loop` and task `3.1`, the other values from the lane file, and `ctx` `env`

#### Scenario: unknown values are null and an inferred actor says so {#verification/FR-1127/S3}
- **GIVEN** a fixture checkout on `main` with no lane file and no `GATEHOUSE_*` variables
- **WHEN** a step is recorded once with `CLAUDECODE` unset and once with `CLAUDECODE=1`
- **THEN** both events have change, task, model and effort null; the first has actor `person` and the second actor `orchestrator`, both with `ctx` `inferred`

#### Scenario: an unwritable events file changes nothing {#verification/FR-1127/S4}
- **GIVEN** the fixture of S1 with the events file not writable
- **WHEN** the fixture gate runs
- **THEN** its output, exit status and catch-ledger row are the same as with a writable file, and one line names the unwritten file

### Requirement: `verification/FR-1128` - events hold no text, mark tests and age out

An event SHALL hold no free text: no message, prompt, command, tool
input, finding text, absolute path or person's name. A finding SHALL be
kept as its step and a signature computed from its normalised first
line. An event written under `MIX_ENV=test`, or for a root below the
system temporary directory, SHALL carry `test: true`. `mix
gatehouse.events exclude` SHALL append an exclusion event naming event
ids and a reason key, and every reader SHALL skip excluded and test
events unless asked for them; no event SHALL be edited in place. `mix
gatehouse.events compact` SHALL replace the events older than the
retention, 180 days unless `.gatehouse.exs` says otherwise, by weekly
aggregate rows holding their counts and sums, and running it twice
SHALL change nothing more.

#### Scenario: a finding becomes a signature {#verification/FR-1128/S1}
- **GIVEN** a failed step whose finding is a three-line stack trace naming `/Users/someone/lagrange/lib/a.ex:12`
- **WHEN** it is recorded as an event
- **THEN** the event's `data` holds the step and a 12-character signature, the line holds neither `/Users/` nor any line of the trace, and the same trace with line `13` gives the same signature

#### Scenario: no input text survives {#verification/FR-1128/S2}
- **GIVEN** generated finding texts, commit subjects and refusal messages
- **WHEN** each is passed to every writer of `verification/FR-1127`
- **THEN** no event line contains a substring of 12 or more characters of the input

#### Scenario: test and excluded events are skipped {#verification/FR-1128/S3}
- **GIVEN** an events file with one event written under `MIX_ENV=test`, two live events and an exclusion event naming the first live one
- **WHEN** a reader counts events, then counts them with `--with-test --with-excluded`
- **THEN** it counts 1, then 3, and the file still holds 4 lines

#### Scenario: old events fold into weekly rows {#verification/FR-1128/S4}
- **GIVEN** five `gate_step` events of one lane from 200 days ago in one week, two of them `failed`, and one event from 10 days ago
- **WHEN** `mix gatehouse.events compact` runs twice
- **THEN** the file holds one aggregate row for that week and lane with count 5 and 2 failed, and the 10-day-old event unchanged, after each run

### Requirement: `verification/FR-1129` - the existing ledgers are imported once

`mix gatehouse.events import` SHALL convert the rows of the catch
ledger, the friction ledger and the verdict record that are not
already in the events file into events marked `imported: true`, taking
the time, sha and branch the row holds and null for the rest, and
SHALL drop the message column of warned and skipped catch rows.
Running it again over the same files SHALL add nothing.

#### Scenario: an import keeps figures and drops text {#verification/FR-1129/S1}
- **GIVEN** a fixture catch ledger with three rows, one `warned` with a message column, a friction ledger with one row and a verdict record with one failed entry
- **WHEN** `mix gatehouse.events import` runs
- **THEN** the events file gains five events marked `imported`, the warned one without its message, the verdict one with a step and a signature

#### Scenario: a second import adds nothing {#verification/FR-1129/S2}
- **GIVEN** the result of S1 and one new catch-ledger row
- **WHEN** the import runs twice more
- **THEN** the events file has gained exactly one event
