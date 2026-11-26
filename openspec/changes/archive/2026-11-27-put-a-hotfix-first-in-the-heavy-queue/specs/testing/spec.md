## ADDED Requirements

### Requirement: `testing/FR-1499` - a hotfix ticket is admitted first

A prepush run with `--hotfix`, local or remote, SHALL mark its heavy ticket
as a hotfix. When a seat is free, the heavy queue SHALL admit the oldest
admissible hotfix ticket before any ticket that is not one, and SHALL NOT
stop a running run for it. Among tickets that are not hotfixes the order
SHALL stay oldest first. The queue status SHALL mark each hotfix ticket.

#### Scenario: a hotfix overtakes older tickets {#testing/FR-1499/S1}
- **GIVEN** a queue with one busy seat and two queued tickets, then a hotfix ticket queued after them
- **WHEN** the seat frees
- **THEN** the hotfix ticket is admitted, and the two older tickets keep their order behind it

#### Scenario: a running run is not stopped {#testing/FR-1499/S2}
- **GIVEN** a queue whose only seat runs a ticket
- **WHEN** a hotfix ticket is queued
- **THEN** the running ticket runs to its end and the hotfix ticket waits for the seat
