## ADDED Requirements

### Requirement: `coding-loop/FR-2106` - a turn that reached no API is the machine's failure, and the host starts no turn until it does

A coder turn of the agent CLI (`coding-loop/FR-007`) whose stream ends in an
API error before any tool call, and whose words say the machine reached no
API (a blocked network such as HTTP 403 "the network this request came from
isn't allowed", a refused connection, a failed name lookup, a proxy that
refused or failed), SHALL end as a harness fault with the error's words, never
as a turn that moved no line. The run SHALL be parked, not failed, so no retry
is charged to the change; it starts again once a probe session is accepted, as
a run a usage limit refused does (`coding-loop/FR-013`). Every account of the
pool (`coding-loop/FR-240`) SHALL be held for `limit_wait:` seconds, so no new
turn starts on the host meanwhile, and the orchestrator's inbox SHALL hold one
open notice for the host, keyed by the host's name, with the error's words. A
held account SHALL not read as a spent usage limit.

#### Scenario: a blocked network ends the turn as the machine's failure {#coding-loop/FR-2106/S1}
- **GIVEN** an agent CLI whose stream is an assistant text and an error result "API Error: Request blocked before it reached Anthropic's API (HTTP 403) ... the network this request came from isn't allowed", with no tool call
- **WHEN** the loop runs the turn
- **THEN** the turn answers the no-egress fault with those words
- **AND** the same error after an `Edit` tool call, a usage limit refusal and an answer that only mentions a refused connection are not that fault

#### Scenario: the loop parks the run, holds every account and alerts once {#coding-loop/FR-2106/S2}
- **GIVEN** a pool of two accounts
- **WHEN** a turn on one of them answers the no-egress fault
- **THEN** both accounts are held, the next turn starts no session and answers the hold
- **AND** a run of the loop parks its task with a `harness_fault` event whose cause is `egress`, and the inbox holds one notice for the orchestrator keyed `egress:<host>` that quotes the error

### Requirement: `coding-loop/FR-2107` - the start's sign-in check proves egress to the API in the turn's environment

The sign-in check of each account before a change's first coder turn
(`coding-loop/FR-471`, `coding-loop/FR-1893`) SHALL, for an account that
answers signed in, also request the agent's API (`ANTHROPIC_BASE_URL` when the
account's environment sets it) with `curl`, in the environment and as the user
the account's turns get. No connection or an HTTP 403 SHALL be that account's
error, named as no egress with the answer's words and the URL; any other HTTP
answer, a 401 among them, SHALL count as reached. When no account reaches the
API, the start SHALL be refused naming each account as reaching no API, not as
signed out, no coder turn SHALL start, and the inbox SHALL hold one open
notice for the host, keyed as in `coding-loop/FR-2106`.

#### Scenario: the sign-in check proves egress in the turn's environment {#coding-loop/FR-2107/S1}
- **GIVEN** an agent CLI that answers signed in
- **WHEN** its check requests an address that refuses the connection, then one that answers 403, then one that answers 401
- **THEN** the first two are no-egress errors naming `HTTP 000` and `HTTP 403` with the answer's words, and the third is signed in
- **AND** an account whose turns run as another user is checked through `lagrange-as` as that user, with the same answers

#### Scenario: no account reaching the API refuses the start {#coding-loop/FR-2107/S2}
- **GIVEN** the default account signed in and the API address refusing connections
- **WHEN** the loop is started twice on a change
- **THEN** each start is refused naming the account as reaching no API in its turn's environment, never as not signed in
- **AND** the inbox holds one notice keyed `egress:<host>`
