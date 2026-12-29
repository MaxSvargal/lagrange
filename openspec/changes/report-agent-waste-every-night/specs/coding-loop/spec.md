## ADDED Requirements

### Requirement: `coding-loop/FR-1667` - a nightly pass reduces each coder session's transcript to figures in the loop store

A nightly pass SHALL read every session transcript of the loop accounts changed in the last 24 hours and record one `waste` event of the loop store per session and round count: the session id, account, change and task (from the session's task run, else the change from its branch), rounds, peak context, price-weighted tokens, rounds before the first edit, tool calls and output bytes by command class, polls of files the session itself wrote and repeated reads of one file. The event SHALL hold counts, command classes and a file base name only, never a prompt, a command line or a tool output. A session recorded with the same rounds SHALL NOT be recorded again. `mix lagrange.loop metrics --waste` SHALL print the 10 sessions of the last day that weigh most, heaviest first.

#### Scenario: a transcript's figures {#coding-loop/FR-1667/S1}
- **GIVEN** a transcript of five rounds in which the session writes a file with `>`, reads it back twice, reads `tasks.md` twice and edits a file in its fourth round
- **WHEN** its figures are taken
- **THEN** they name 5 rounds, the peak context, 3 rounds before the first edit, 2 polls, 1 repeated read, and calls and bytes per class such as `mix format`, `cat`, `Read` and `wait-loop`; a message streamed in two lines is one round

#### Scenario: no text reaches the figures {#coding-loop/FR-1667/S2}
- **GIVEN** a transcript whose prompt, command lines and outputs hold a secret string
- **WHEN** its figures are taken and encoded
- **THEN** the secret, the command text and the output text appear nowhere in them, and a command that is not a plain word is class `other`

#### Scenario: one event per session with its change and task {#coding-loop/FR-1667/S3}
- **GIVEN** transcripts of two loop accounts, one older than a day and one of an account that is not named, and a task run for one session
- **WHEN** the nightly pass runs twice
- **THEN** the first run records one event per recent session of the named accounts, the change and task of the run for its session and the change of the branch for the other; the second records none; a session that ran on is recorded again with its new rounds

#### Scenario: the top-10 waste table {#coding-loop/FR-1667/S4}
- **GIVEN** twelve recorded sessions with different weighted tokens
- **WHEN** `mix lagrange.loop metrics --waste` runs
- **THEN** it prints a head line and 10 session lines, heaviest first; with `--scan DIR` it records the transcripts first, and with `--json` it prints the rows

### Requirement: `coding-loop/FR-1668` - the health pass alerts on the sessions past a bound

The health pass (`coding-loop/FR-1616`) SHALL find one `waste:sessions` for all sessions recorded in the last 24 hours whose rounds are over 100, peak context over 200,000 tokens, polls over 20, repeated reads over 5, or output bytes of one command class over 100,000. The finding SHALL give the number of those sessions, the number per bound, and for the three with the most weighted tokens the session, its change and task, and each figure with its bound; a session on a bound or older than a day SHALL not count. It SHALL find one `waste:drafts` for all drafts the pass wrote in the last 7 days, naming each class once with its bytes and path. Each finding SHALL be one alert item of `coding-loop/FR-1617`, its text revised by each pass.

#### Scenario: a session past each bound {#coding-loop/FR-1668/S1}
- **GIVEN** five sessions of the last day, each past a bound
- **WHEN** the health pass runs
- **THEN** it finds one `waste:sessions` with the count 5, the count per bound and the costliest three, and opens one alert item for it; a sixth session revises that item and opens none, and the item is resolved when all are older than a day

#### Scenario: a session inside its bounds {#coding-loop/FR-1668/S2}
- **GIVEN** a session exactly on every bound, a quiet session and a session of two days ago with 500 rounds
- **WHEN** the health pass runs
- **THEN** it finds none; a `limits` option overrides a bound

#### Scenario: a draft the pass wrote {#coding-loop/FR-1668/S3}
- **GIVEN** two `waste_draft` events of one draft and one of another in the last week
- **WHEN** the health pass runs
- **THEN** it finds `waste:drafts` once, naming each class once, its bytes and its draft's path

### Requirement: `coding-loop/FR-1669` - a command class that grows week over week opens or extends a draft change

The nightly pass SHALL find each command class whose output bytes per session this week are at least 1.5 times those of the week before, whose total this week is over 100,000 bytes and which has at least 5 sessions in each week, and SHALL open the draft change `cut-agent-waste-in-CLASS` under its drafts directory with the figures as an Evidence line of its design, or add one Evidence line to that draft when it exists, once per class and ISO week, each recorded as a `waste_draft` event.

#### Scenario: a class that grew opens a draft {#coding-loop/FR-1669/S1}
- **GIVEN** six sessions a week ago printing 10,000 bytes of `cat` each and six this week printing 40,000
- **WHEN** the pass runs with a drafts directory
- **THEN** the draft `cut-agent-waste-in-cat` exists with `status: draft`, a proposal, a design whose Evidence names 40,000 and 10,000 bytes and the week, and a task; one `waste_draft` event is recorded

#### Scenario: the same week once, a later week one line more {#coding-loop/FR-1669/S2}
- **GIVEN** the draft above
- **WHEN** the pass runs again the same week, then a week later with the class grown again
- **THEN** the first run writes nothing and the second adds exactly one Evidence line

#### Scenario: no growth, no draft {#coding-loop/FR-1669/S3}
- **GIVEN** a class whose sessions doubled in number but not in bytes per session, one that grew by under half, one under 100,000 bytes, and one with fewer than 5 sessions in a week
- **WHEN** the pass runs
- **THEN** it writes no draft and no drafts directory
