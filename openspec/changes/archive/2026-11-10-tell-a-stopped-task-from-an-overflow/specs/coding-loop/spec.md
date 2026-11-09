## ADDED Requirements

### Requirement: `coding-loop/FR-242` - a partial note below the soft share is a stop, not an overflow

The runner SHALL count a turn's `partial` closing note as a `soft` overflow
(`coding-loop/FR-053`) only when a model call of that turn held at least the
soft share of `session_tokens`, the point at which the runner delivers the
stable-point message. A turn that ends with a `partial` note while every call
of it stayed below the soft share SHALL be a stop: the runner SHALL keep the
run's diff under its ref, SHALL commit no stable part, SHALL record a
`stopped` event with the task, the turn's peak and the soft share, SHALL NOT
record an overflow event, and SHALL park the task with the ask
`blocked: task ID: TEXT`, where TEXT is the first line of the note's
`blocked`, else of its `not_done`, else of its `next`, cut to 200
characters. The loop SHALL go on to the next task as after any park.

#### Scenario: a partial note far below the soft share parks with its reason {#coding-loop/FR-242/S1}
- **GIVEN** `session_tokens: 220000` and `soft_share: 0.8`, and task 1.1 whose turn makes calls of 29000, 40000 and 47520 tokens and ends with a `partial` note whose `not_done` is "waits for change x to land" and that carries no `blocked` and no `rest_tokens`
- **WHEN** the turn ends
- **THEN** run 1.1 parks with the ask `blocked: task 1.1: waits for change x to land`, a `stopped` event records 47520 and 176000, no `overflow` event exists, `status` lists no overflow, and task 1.2 runs

#### Scenario: a partial note past the soft share stays an overflow {#coding-loop/FR-242/S2}
- **GIVEN** the same budget, and task 1.1 whose turn makes calls of 100000, 180000 and 181000 tokens and ends with a `partial` note whose `rest_tokens` is 40000
- **WHEN** the turn ends
- **THEN** an `overflow` event of kind `soft` records the outcome `continue`, and no `stopped` event exists

#### Scenario: a recorded server turn that stopped at 35350 tokens replays to a stop {#coding-loop/FR-242/S3}
- **GIVEN** `session_tokens: 220000` and `soft_share: 0.8`, and the recorded turn `test/fixtures/loop/turns/stopped-short-6.2.jsonl` of loop `992c9dd5`, whose four calls peak at 35350 tokens and whose `partial` note carries no `blocked` and no `rest_tokens`, replayed through `Lagrange.Loop.ReplayCli` and the real `Lagrange.Loop.Agent.Cli` as task 1.1's turn
- **WHEN** the turn ends
- **THEN** run 1.1 parks with the ask `blocked: task 1.1: ` followed by the note's `not_done`, no `overflow` event exists, a `stopped` event records 35350 and 176000, and task 1.2 converges

### Requirement: `coding-loop/FR-243` - an overflow with no estimate of the rest parks for a choice

When a task overflows (`coding-loop/FR-053`) and its note carries no integer
`rest_tokens`, or the turn left no note, the runner SHALL record the outcome
`choose` with the reason "no estimate of the rest" and SHALL park the task
with the ask to choose continue, split or rewrite. The runner SHALL record
`split` only for an integer estimate larger than the room of a new session.

#### Scenario: a soft overflow without an estimate parks for a choice {#coding-loop/FR-243/S1}
- **GIVEN** `session_tokens: 220000` and `soft_share: 0.8`, and task 1.1 whose turn makes calls of 100000, 180000 and 181000 tokens and ends with a `partial` note with no `rest_tokens` and no `blocked`
- **WHEN** the turn ends
- **THEN** the `overflow` event records the outcome `choose`, and run 1.1 parks with the ask `overflow: choose continue, split or rewrite for task 1.1 (no estimate of the rest)`

#### Scenario: an estimate that does not fit still splits {#coding-loop/FR-243/S2}
- **GIVEN** the same budget and turn, with a `partial` note whose `rest_tokens` is 300000
- **WHEN** the turn ends
- **THEN** the `overflow` event records the outcome `split`, and the ask begins `overflow: split the rest of task 1.1`

### Requirement: `coding-loop/FR-244` - status shows a session's start context apart from its re-read tokens, and a turn's output from its result

Each coder turn event SHALL record `start_context`, the context (input,
cache-creation and cache-read tokens) of the turn's first model call. A turn's
output tokens SHALL be the `output_tokens` of its `result` event's usage when
that event reports them, and the sum over its calls otherwise. Per coder
session, `mix lagrange.loop status` SHALL show the start context of the
session's first turn next to its peak, budget and budget left, and SHALL print
the ramp-up of `coding-loop/FR-034` as tokens re-read, a sum over model calls
that the budget is never compared with.

#### Scenario: output tokens come from the result event {#coding-loop/FR-244/S1}
- **GIVEN** the recorded stream `test/fixtures/loop/streams/usage_peak.jsonl`, whose `assistant` events report 16, 8 and 27 output tokens over three calls and whose `result` event reports 316
- **WHEN** the runner reads the turn's figures
- **THEN** the turn records 316 output tokens

#### Scenario: the start context stands beside the budget, the ramp-up apart {#coding-loop/FR-244/S2}
- **GIVEN** `session_tokens: 220000` and a coder session whose one turn makes calls of 29559 and 34569 tokens with 100 output tokens each and edits no file
- **WHEN** a person runs `status`
- **THEN** the session's line shows start 29559, peak 34569, budget 220000 and 185431 left, and ramp-up 64328 tokens re-read

### Requirement: `coding-loop/FR-245` - one command turns a recorded coder turn into a replay fixture

`mix lagrange.loop record_turn TRANSCRIPT NAME` SHALL read one agent CLI
session transcript, from a path or from standard input when TRANSCRIPT is
`-`, and SHALL write `test/fixtures/loop/turns/NAME.jsonl` in the
`stream-json` shape `Lagrange.Loop.ReplayCli` replays: one `assistant` event
per model call with its id, its usage (input, cache-creation, cache-read and
output tokens) and its `tool_use` names, then one `result` event with the
summed usage and the closing note the turn's `StructuredOutput` call gave.
The fixture SHALL hold no prompt, no tool input other than the note, and no
tool result; it SHALL replace the home directory with `~`. When the fixture
would hold a string shaped like a credential (an `sk-` key, a bearer token,
an OAuth token) or an IPv4 address, the command SHALL write nothing and
SHALL name the field. A server turn becomes a fixture in one command:
`ssh HOST cat TRANSCRIPT | mix lagrange.loop record_turn - NAME`.

#### Scenario: a transcript becomes a fixture with usage, tool names and the note only {#coding-loop/FR-245/S1}
- **GIVEN** a transcript with a user prompt, three calls whose messages repeat per content block, a `Bash` call whose input and result name the home directory, and a closing `StructuredOutput` call
- **WHEN** a person runs `record_turn` on it
- **THEN** the fixture holds three `assistant` events with their usage and tool names and one `result` event with the note and the summed usage, and it contains neither the prompt, the `Bash` input, the tool result nor the home directory

#### Scenario: a credential-shaped string writes no fixture {#coding-loop/FR-245/S2}
- **GIVEN** the same transcript whose closing note's `next` holds `sk-ant-` followed by 40 characters
- **WHEN** a person runs `record_turn` on it
- **THEN** the command exits non-zero naming the `next` field of the note, and no fixture file exists

#### Scenario: a recorded fixture replays to the transcript's peak {#coding-loop/FR-245/S3}
- **GIVEN** the fixture `record_turn` wrote from the transcript of `coding-loop/FR-245/S1`
- **WHEN** it replays through `Lagrange.Loop.ReplayCli` as a coder turn
- **THEN** the turn event's `turn_peak` equals the largest call context of the transcript

### Requirement: `coding-loop/FR-246` - a change to the loop's accounting lands after one real attended turn

`mix lagrange.loop rehearse CHANGE` SHALL create a scratch repository with a
one-task fixture change, SHALL run `mix lagrange.loop run` on it attended with
the cheapest model of the loop's model table, and SHALL write
`openspec/changes/CHANGE/rehearsal.txt` with the agent CLI version, the model,
the tree hash of `packages/lagrange_loop/lib` it ran on, and the status lines
`mix lagrange.loop status` printed for the run. A `precommit` step SHALL fail
a diff that changes `runner.ex`, `prompt.ex`, `status.ex` or a file under
`agent/` in `packages/lagrange_loop/lib/lagrange/loop/` when the change named
by the branch carries no `rehearsal.txt` or one whose tree hash differs from
the tree being committed, and SHALL name `mix lagrange.loop rehearse CHANGE`
as the fix. A lane hand-back for such a change SHALL quote the status lines.

#### Scenario: an accounting diff without a rehearsal fails the step {#coding-loop/FR-246/S1}
- **GIVEN** a branch of change `c` whose diff changes `packages/lagrange_loop/lib/lagrange/loop/runner.ex`, and no `openspec/changes/c/rehearsal.txt`
- **WHEN** `precommit` runs
- **THEN** the `loop.rehearsal` step fails naming `mix lagrange.loop rehearse c`

#### Scenario: a rehearsal of another tree fails, one of this tree passes, other diffs need none {#coding-loop/FR-246/S2}
- **GIVEN** the same branch with a `rehearsal.txt` whose tree hash is that of the base, then one whose tree hash is that of the committed `packages/lagrange_loop/lib`, then a branch whose diff changes only `packages/lagrange_loop/test/`
- **WHEN** `precommit` runs on each
- **THEN** the first fails naming `mix lagrange.loop rehearse c`, the second passes, and the third passes with no `rehearsal.txt`

#### Scenario: a rehearsal runs one real turn and records its status lines {#coding-loop/FR-246/S3}
- **GIVEN** a signed-in agent CLI, in the `integration_cli` tier
- **WHEN** a person runs `mix lagrange.loop rehearse c`
- **THEN** the scratch loop converges its one task, and `openspec/changes/c/rehearsal.txt` holds the CLI version, the cheapest model, the tree hash of `packages/lagrange_loop/lib` and a `status` session line with `peak` and `budget`
