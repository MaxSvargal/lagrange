## ADDED Requirements

### Requirement: `coding-loop/FR-646` - the loop journals its claims, holds, parks and host verdicts

The loop SHALL append one journal event when it takes or releases a claim, places or lifts a hold, parks a task, and reads a finished or classified row of the host's verdict stream. A hold, a park and a red or classified verdict SHALL carry the cause fields of `verification/FR-1377`; each event SHALL name its undo. A record the journal refuses SHALL be printed and SHALL NOT stop the claim, hold, park or reaction.

#### Scenario: a claim and its release {#coding-loop/FR-646/S1}
- **GIVEN** a loop that claims change `a` and then releases it
- **WHEN** the journal is read
- **THEN** it holds a `claim` event of `a` with undo `release:a`, then a `claim_released` event of `a`

#### Scenario: a hold placed and lifted {#coding-loop/FR-646/S2}
- **GIVEN** a hold placed on target `load:host` and then lifted
- **WHEN** the journal is read
- **THEN** it holds a `hold` event with cause `load`, class `host` and undo `lift:<id>`, then a `hold_lifted` event of the same hold id

#### Scenario: a classified red {#coding-loop/FR-646/S3}
- **GIVEN** a verdict stream row of gate `prepush` at commit `abc1234` classified `load`
- **WHEN** the reactor handles it
- **THEN** the journal holds a `host_verdict` event with sha `abc1234`, cause `load`, class `host`, artifact `stream:<row id>` and undo `rerun:prepush`

#### Scenario: an unwritable journal {#coding-loop/FR-646/S4}
- **GIVEN** a checkout whose events file cannot be written
- **WHEN** a hold is placed
- **THEN** the hold is placed and the refusal is printed to standard error

### Requirement: `coding-loop/FR-647` - status shows every open stop in one shape

`mix lagrange.loop status` SHALL open with a `Stops` block read from the journal: one line per open hold, park, red or overload of the last 24 hours with its class, cause, target, sha, log and age, sorted by class and then oldest first, and `Stops: none` when there is none. A stop SHALL be open until its closing record: a lift of the same hold, a later outcome of the same task, or a later green of the same gate.

#### Scenario: an open hold and a closed red {#coding-loop/FR-647/S1}
- **GIVEN** a journal with a `hold` on `load:host` not lifted, and a red `host_verdict` of gate `prepush` followed by a green one
- **WHEN** status runs
- **THEN** the `Stops` block shows one line, `host load load:host`, with its sha, log and age

#### Scenario: one source for stops {#coding-loop/FR-647/S2}
- **GIVEN** a journal with a park of change `a` task `1.1` with cause `person`, and a hold lifted later
- **WHEN** status runs
- **THEN** the `Stops` block shows the park as `person person a 1.1` and nothing for the lifted hold
