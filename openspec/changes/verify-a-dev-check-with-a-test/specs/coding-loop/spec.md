## ADDED Requirements

### Requirement: `coding-loop/FR-1551` - a dev check is done by a test, never parked

The coder's system prompt and the loop branch of
`lagrange-lane-protocol` SHALL say that a task asking to verify on a dev
server, against a dev database, with an `.env` or in a browser is done
by a test that drives the same path the dev server would, with fakes
for model calls and a browser journey only for a core flow; that the
task records the test and its result; and that a missing dev server,
dev database, `.env` or browser is never `missing_machine`. When a
coder's blocked note of kind `missing_machine` or `needs_person` has
evidence naming a dev server, a dev database, an `.env`, a dev port or
a browser, the runner SHALL resume the session once with that rule and
SHALL NOT park it; a second such note SHALL park as a blocked note does
today.

#### Scenario: the prompt and the protocol state the rule {#coding-loop/FR-1551/S1}
- **WHEN** the loop renders the coder's system prompt and the lane protocol skill is read
- **THEN** both hold "is done by a test that drives the same path the dev server would" and "is never `missing_machine`"

#### Scenario: a dev-server note goes back once {#coding-loop/FR-1551/S2}
- **WHEN** a scripted coder returns `blocked` with kind `missing_machine` and evidence "no dev Postgres on 5434, no .env", then on resume returns a finished note
- **THEN** the runner resumes the session once with the rule's sentence, no inbox item is opened, and the task is judged by the runner's gate

#### Scenario: a second dev-server note parks {#coding-loop/FR-1551/S3}
- **WHEN** the scripted coder returns the same dev-server note twice
- **THEN** the runner parks the task once with an ask carrying kind `missing_machine`
