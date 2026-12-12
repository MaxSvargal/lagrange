## ADDED Requirements

### Requirement: `coding-loop/FR-2635` - the loop never starts a deferred task or change, and a deferred task does not hold its change

The task picker SHALL start no run for a task deferred by `{later: REASON}` (`verification/FR-9162`) and SHALL pass it over without a `skipped` event, so it does not make its change `waiting` nor hold its dependents as `coding-loop/FR-430` and `coding-loop/FR-235` do. The runner SHALL treat a change whose every task is ticked or deferred as finished: it runs the finish gate and archives it (`coding-loop/FR-269`). The watch SHALL neither start nor plan a change whose roadmap state is `deferred` (`verification/FR-9163`), and SHALL name it in the wait line of each dependent it holds.

#### Scenario: a later task is passed over and the change finishes {#coding-loop/FR-2635/S1}
- **GIVEN** open tasks 1.1, 1.2 `{later: v3}` and 1.3
- **WHEN** the loop runs the change
- **THEN** 1.1 and 1.3 get runs, no `skipped` event names 1.2, and the finish gate runs

#### Scenario: a deferred change is not started {#coding-loop/FR-2635/S2}
- **GIVEN** approved, planned A with `deferred: v3` and approved, planned B depending on A
- **WHEN** the watch decides
- **THEN** it starts neither A nor B, plans neither, and B's wait line names A as deferred until v3

### Requirement: `coding-loop/FR-2636` - an unreachable public source is not a missing machine

The check of a closing note's `blocked` (`coding-loop/FR-780`) SHALL send the session back, with no ask and no park, when the note's kind is `missing_machine` and its evidence is a network failure (a curl error, an unresolved host, a refused, reset, unreachable or timed-out connection, or a failed TLS handshake) that names a public host name (its last label a two-letter country code or a common generic top-level domain, not a source file extension) and names no IP address, no `localhost` and no ssh connection. The line it sends back SHALL tell the coder to build on fixtures made from the source's published schemas or documents, to mark the live part of the task `{later: live check HOST}` (`verification/FR-9162`), and to end the turn. Any other `missing_machine` note SHALL be routed as before. The coder's system prompt and the lane protocol SHALL say that an unreachable external service or live source is not a blocker.

#### Scenario: a public source behind a TLS failure {#coding-loop/FR-2636/S1}
- **GIVEN** a `missing_machine` note on `EIS (zakupki.gov.ru)` with evidence `curl: (35) SSL_connect: SSL_ERROR_SYSCALL in connection to zakupki.gov.ru:443`
- **WHEN** the check reads it
- **THEN** it sends the session back with a line naming fixtures and `{later: live check zakupki.gov.ru}`

#### Scenario: a private machine still goes to a person {#coding-loop/FR-2636/S2}
- **GIVEN** a `missing_machine` note whose evidence is `ssh: connect to host 10.0.0.5 port 22: Connection refused`, and one whose evidence is `lsusb: no device 0bda:2838`
- **WHEN** the check reads each
- **THEN** each is routed
