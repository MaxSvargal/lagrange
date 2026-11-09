## ADDED Requirements

### Requirement: `verification/FR-1135` - an accepted SCR may rewrite the task it covers

The `Gatehouse.OpenSpec.TaskLedger` check SHALL accept a change to a
task's text when an SCR under the changes directory has a `Covers:` line
naming that task as `<tasks path>#<task number>` and is accepted: it
holds a line `Decision: accepted ...`, `Status: accepted` or `Status:
applied`. For an agent actor, the SCR SHALL count only as the base holds
it; an acceptance added by the agent's own diff SHALL NOT count. A text
change no accepted SCR covers, a lost task and a tick without its lines
SHALL be judged as `verification/FR-1004` says.

#### Scenario: a person applies an accepted SCR {#verification/FR-1135/S1}
- **GIVEN** a work branch whose diff rewrites task 2.3 and adds an SCR with `Covers: <tasks path>#2.3` and `Decision: accepted as proposed`
- **WHEN** the check runs for a person
- **THEN** it ends `ok`

#### Scenario: an agent applies an SCR accepted on the base {#verification/FR-1135/S2}
- **GIVEN** a base that holds an accepted SCR covering task 2.3
- **WHEN** an agent's diff rewrites task 2.3
- **THEN** the check ends `ok`

#### Scenario: an agent cannot accept its own SCR {#verification/FR-1135/S3}
- **GIVEN** a base with no SCR
- **WHEN** an agent's diff adds an SCR with `Status: decided`, `Decision: accepted as proposed` and `Covers: <tasks path>#2.3`, and rewrites task 2.3
- **THEN** the check blocks and names task 2.3

#### Scenario: an open or uncovering SCR changes nothing {#verification/FR-1135/S4}
- **GIVEN** a base that holds an SCR covering task 2.3 with only a `Recommended:` line, and an accepted SCR covering task 2.2
- **WHEN** an agent's diff rewrites task 2.3
- **THEN** the check blocks and names task 2.3, and for a person it ends `warned`

#### Scenario: a rejected SCR does not sanction {#verification/FR-1135/S5}
- **GIVEN** a base that holds an SCR covering task 2.3 with `Decision: rejected`
- **WHEN** an agent's diff rewrites task 2.3
- **THEN** the check blocks and names task 2.3
