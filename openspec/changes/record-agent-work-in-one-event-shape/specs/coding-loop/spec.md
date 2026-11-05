## ADDED Requirements

### Requirement: `coding-loop/FR-168` - every agent's token use and price is recorded

`mix gatehouse.sessions ingest` SHALL read the agent harness's session
transcripts, top-level sessions and the subagent transcripts under
them, whose working directory is a worktree of this checkout, and
append one `agent_usage` event per agent with its input, cache-write,
cache-read and output tokens counted once per distinct message id, its
model, effort, tool uses, first and last timestamps, whether it
finished, and its parent's id. Lane, change and task SHALL come from
the lane context file of the agent's working directory, else from its
branch. The event SHALL carry USD priced from the `prices:` table of
`.gatehouse.exs` and the table's `prices_as_of:` date, and null USD for
a model the table does not price.
A second ingest of an unchanged transcript SHALL add nothing, and of a
grown one SHALL add one event for the new message ids only. No
message, prompt or tool input SHALL be stored.

#### Scenario: usage is counted once per message {#coding-loop/FR-168/S1}
- **GIVEN** a fixture subagent transcript in which message `m1` appears on three lines with 100 input and 50 output tokens, and message `m2` once with 10 and 5
- **WHEN** the ingest runs
- **THEN** one `agent_usage` event holds 110 input and 55 output tokens

#### Scenario: priced and unpriced models {#coding-loop/FR-168/S2}
- **GIVEN** the transcript of S1 on model `a`, a second on model `b`, and a price table dated `2026-11-01` pricing `a` at 3 USD per million input and 15 per million output tokens and not pricing `b`
- **WHEN** the ingest runs
- **THEN** the first event's USD is 0.001155 with `prices_as_of` `2026-11-01`, and the second's USD is null with its tokens kept

#### Scenario: idempotent, with a delta for growth {#coding-loop/FR-168/S3}
- **GIVEN** the result of S1
- **WHEN** the ingest runs again, then the transcript gains message `m3` with 7 input tokens and the ingest runs once more
- **THEN** the second run adds nothing and the third adds one event holding 7 input tokens for the same agent

#### Scenario: attribution to the lane and the parent {#coding-loop/FR-168/S4}
- **GIVEN** a fixture top-level session in the main checkout that spawned a subagent whose working directory is a worktree with a lane file naming change `x` and task `1.2`
- **WHEN** the ingest runs
- **THEN** the session's event has actor `orchestrator`, the subagent's has actor `subagent`, change `x`, task `1.2` and the session as its parent

#### Scenario: other repositories and text are left out {#coding-loop/FR-168/S5}
- **GIVEN** fixture transcripts whose messages hold the marker `SECRET-TEXT-42`, one of them with a working directory outside this checkout
- **WHEN** the ingest runs
- **THEN** no event names the outside transcript and the events file does not contain the marker

### Requirement: `coding-loop/FR-169` - time spent waiting is recorded by what was waited on

Each wait of an agent SHALL be recorded as a `wait` event naming what
was waited on and its length in milliseconds: on the heavy-run lock,
from the start of waiting to holding it, zero when it was free; on the
landing queue, from a lane's entry to the start of its landing run; on
a person, from an `AskUserQuestion` use to its answer in an
orchestrator's transcript. Each run of the person queue SHALL append
`opened` for an item id it has not recorded open and `closed` for a
recorded open id it no longer lists.

#### Scenario: a contended and a free heavy-run lock {#coding-loop/FR-169/S1}
- **GIVEN** the heavy-run lock held by a fixture holder and a clock seam
- **WHEN** a second run waits until the holder releases at clock time 4,000 ms after it started waiting, then a third run takes the free lock
- **THEN** two `wait` events on `heavy_run` hold 4000 and 0 ms

#### Scenario: a question's answer time {#coding-loop/FR-169/S2}
- **GIVEN** a fixture orchestrator transcript with an `AskUserQuestion` use at 10:00:00 and its result at 10:07:30
- **WHEN** the ingest runs
- **THEN** one `wait` event on `person` holds 450000 ms

#### Scenario: person items open and close {#coding-loop/FR-169/S3}
- **GIVEN** a fixture tree with one draft change awaiting approval
- **WHEN** the person queue runs, the change is approved, and the queue runs again
- **THEN** the events file holds one `person_item` `opened` and one `closed` for the same item id

### Requirement: `coding-loop/FR-170` - each agent's hand-back, resumes, nudges, questions and stalls are counted

The session ingest SHALL append one `agent_reliability` event per agent
holding: whether its hand-back failed, meaning it finished with no text
in its last message or its lane has a lane file and no `lane_reported`
event; the number of messages sent to it after its last line
(resumes) and while it ran (nudges); the number of questions it asked,
counting each `AskUserQuestion` use and a final text ending in a
question mark, with `never_ask` true when its brief holds a configured
never-ask marker; and the number of stalls, gaps of 15 minutes or more
between a tool result or a user line and its next assistant line.

#### Scenario: a hand-back with no text fails {#coding-loop/FR-170/S1}
- **GIVEN** two finished fixture subagents, one whose last message is a tool use only and one whose last message is a text report
- **WHEN** the ingest runs
- **THEN** the first has `handback_failed` true and the second false

#### Scenario: resumes and nudges {#coding-loop/FR-170/S2}
- **GIVEN** a fixture parent that sends a message to agent `a` after `a`'s last line and to agent `b` between two of `b`'s lines
- **WHEN** the ingest runs
- **THEN** `a` has 1 resume and 0 nudges, and `b` has 0 resumes and 1 nudge

#### Scenario: questions under a never-ask brief {#coding-loop/FR-170/S3}
- **GIVEN** a fixture subagent whose brief holds `Do not stop to ask`, that used `AskUserQuestion` once and ended with `Shall I continue?`
- **WHEN** the ingest runs
- **THEN** it has 2 questions and `never_ask` true

#### Scenario: a long tool call is not a stall {#coding-loop/FR-170/S4}
- **GIVEN** a fixture subagent with a 20-minute gap between a tool use and its result, and a 20-minute gap between a tool result and the next assistant line
- **WHEN** the ingest runs
- **THEN** it has 1 stall

### Requirement: `coding-loop/FR-171` - each review finding ends confirmed or dismissed

Each finding of a diff review and of a reviewer's verdict SHALL be
recorded as a `review_finding` event keyed by change, file, rule and a
hash of the cited line, holding no message. When the change lands each
recorded finding SHALL get one `review_disposition`: `confirmed` when
the cited line is gone or a later review run no longer reports it,
`dismissed` when it is still reported, and the value a person or the
orchestrator set with `mix gatehouse.review --mark` when one was set.

#### Scenario: a finding fixed before landing is confirmed {#coding-loop/FR-171/S1}
- **GIVEN** a fixture lane whose review reported a finding on a line that a later commit changed
- **WHEN** the lane lands
- **THEN** the finding has one disposition `confirmed`, and neither event holds the finding's message

#### Scenario: a finding left in place is dismissed, unless marked {#coding-loop/FR-171/S2}
- **GIVEN** a fixture lane with two findings still reported at landing, one of them marked `confirmed` with `mix gatehouse.review --mark`
- **WHEN** the lane lands
- **THEN** the unmarked finding is `dismissed` and the marked one `confirmed`
