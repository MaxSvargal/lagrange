## ADDED Requirements

### Requirement: `deployment/FR-379` - the loop database's limit never locks out an open session

The databases role SHALL count the sessions open on the loop owner's
database and SHALL set its `CONNECTION LIMIT` to the larger of
`deployment/FR-377`'s figure and that count plus the reserve, so a
converge never leaves a new session refused while old ones are open.
When it holds the limit above `deployment/FR-377`'s figure, it SHALL
print one line saying so and that the limit drops to that figure on a
later converge once the old sessions end. The budget SHALL count the
limit the role sets.

#### Scenario: old sessions above the computed limit {#deployment/FR-379/S1}
- **GIVEN** the dev server's rows, which compute a limit of 88, and 240 sessions open on `lagrange_loop_dev1`
- **WHEN** the databases role converges the loop owner
- **THEN** the database's connection limit is 260, the budget's figure for the same rows and sessions, and the converge prints that the limit will drop on a later converge once old sessions end

#### Scenario: few sessions leave the computed limit {#deployment/FR-379/S2}
- **GIVEN** the same rows and 10 sessions open
- **WHEN** the databases role converges the loop owner
- **THEN** the limit is 88 and no such line is printed

#### Scenario: the budget counts the held limit {#deployment/FR-379/S3}
- **GIVEN** one account of 4 turns, which computes a loop database of 24, and 240 open sessions
- **WHEN** the budget is counted with the open sessions
- **THEN** the loop database counts 260, and the whole budget adds the heavy runs' share to it; with 4 open sessions it counts 24
