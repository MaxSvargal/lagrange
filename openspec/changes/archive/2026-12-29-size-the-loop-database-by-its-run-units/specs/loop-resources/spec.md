## ADDED Requirements

### Requirement: `coding-loop/FR-734` - a loop command waits for a loop database connection

A `mix lagrange.loop` command that cannot get a loop database
connection because the database is at its connection limit, or its
pool checkout times out, SHALL wait and try again with backoff
instead of ending. Within 10 seconds of its first refusal, and then
every 60 seconds, it SHALL print one line `waiting for a loop database
connection: <seconds>s`. It SHALL run once a connection frees. Past
10 minutes it SHALL end with exit 75 and the line `no loop database
connection after 10 minutes; the loop database is at its limit`,
never with a raw `DBConnection` error. Any other connection error
SHALL end the command at once with its text.

#### Scenario: a command waits and runs {#coding-loop/FR-734/S1}
- **GIVEN** a loop repo whose connection attempts are refused with `too many connections` three times, then succeed
- **WHEN** `mix lagrange.loop status` runs
- **THEN** it prints one wait line within 10 seconds, then the status, and exits 0

#### Scenario: a wait past the bound ends with the named error {#coding-loop/FR-734/S2}
- **GIVEN** a loop repo whose attempts are always refused for the limit, and a clock that advances
- **WHEN** a command passes 10 minutes of waiting
- **THEN** it exits 75 with the named line and no `DBConnection` text, having printed a wait line each minute

#### Scenario: a wrong password does not wait {#coding-loop/FR-734/S3}
- **GIVEN** a loop repo whose attempts fail with an authentication error
- **WHEN** a command runs
- **THEN** it ends at once with that error and prints no wait line

### Requirement: `coding-loop/FR-735` - setup's migration waits for the database the same way

`mix lagrange.loop setup` SHALL take the migration lock under the wait
of `coding-loop/FR-734`: a refusal for the limit, a checkout timeout
or a lock held by another migration SHALL wait with the same lines and
bound, and the migrations SHALL run once the lock is taken.

#### Scenario: a migration lock held by another setup {#coding-loop/FR-735/S1}
- **GIVEN** a second `setup` holding the migration lock for 20 seconds
- **WHEN** `setup` runs
- **THEN** it prints a wait line, migrates after the lock frees and exits 0
