## MODIFIED Requirements

### Requirement: `coding-loop/FR-052` — a session holds at most its budget and rotates at a task boundary

`loop: [session_tokens:]` (default 220000) SHALL be the most context a
coder session may hold: the peak, over the session's model calls, of the
input, cache-creation and cache-read tokens the agent CLI's JSON stream
reports for each call, not the tokens billed over the session. Config
load SHALL refuse a `session_tokens` that exceeds, for the model of any
role and radius (`coding-loop/FR-022`), that model's context window
less its output reserve (the model entry's maximum output tokens),
naming the setting, the model and both figures. The runner SHALL read
each call's usage from the stream and keep the session's peak. At a task
boundary the runner SHALL end the session and start the next task in a
new session (`coding-loop/FR-033`) when the session's peak context plus
the next task's estimate exceeds the soft share of `session_tokens`
(`coding-loop/FR-053`), when the batch ends
(`coding-loop/FR-051`), when a task parked, when the restart ran
(`coding-loop/FR-004`), or when a task overflowed
(`coding-loop/FR-053`). The runner SHALL end a session inside a task
only at the hard limit of `coding-loop/FR-053`. A task's estimate SHALL
be the `{tokens: N}` its line in `tasks.md` carries, or, when it carries
none, the mean tokens per closed task of the session. Each prompt the
loop sends a coder SHALL state `session_tokens` and the budget left
(`session_tokens` less the peak). Each task's run event SHALL record its
estimate, its actual size (its peak context less the session's context
when it started) and the session's peak. `status` SHALL show each live
session's peak context, budget and budget left.

#### Scenario: rotation by budget {#coding-loop/FR-052/S1}
- **GIVEN** `session_tokens: 220000`, a session whose peak context is 180000 after task 1.2, and task 1.3 marked `{tokens: 50000}`
- **WHEN** 1.2 closes
- **THEN** 1.3 starts in a new session

#### Scenario: a budget the model cannot hold {#coding-loop/FR-052/S2}
- **GIVEN** `session_tokens: 220000` and a coder model whose context window is 200000 with an output reserve of 32000
- **WHEN** the loop loads its settings
- **THEN** it refuses naming `session_tokens`, the model, 220000 and 168000, and no coder turn ran

#### Scenario: the budget in the prompt {#coding-loop/FR-052/S3}
- **GIVEN** `session_tokens: 220000` and a session whose peak context is 90000 after task 1.1
- **WHEN** the session receives task 1.2
- **THEN** 1.2's prompt states 220000 and 130000 left

#### Scenario: the peak is read per call from a recorded stream {#coding-loop/FR-052/S4}
- **GIVEN** a `stream-json` transcript recorded from the agent CLI over one session of at least three model calls, whose largest per-call input, cache-creation and cache-read tokens are below the usage the `result` event sums over the session
- **WHEN** the runner reads the transcript
- **THEN** the session's peak equals the largest call's sum of input, cache-creation and cache-read tokens, not the `result` event's total, and the run event records that figure
