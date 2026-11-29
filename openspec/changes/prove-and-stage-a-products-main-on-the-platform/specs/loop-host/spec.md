## MODIFIED Requirements

### Requirement: `deployment/FR-256` - a loop account starts and awaits a prepush run with one command

For each account whose row works in a repository marked `prepush: true`, the loop_host play SHALL install `/usr/local/bin/lagrange-prepush`, write the account's `~/.config/lagrange/prepush.env` from the row, the role's variables and the account's uid, and clone the repository's mirror to the account's prepush directory when it is missing. `lagrange-prepush BRANCH [SHA]`, run by the account, SHALL start the transient user unit `lagrange-prepush-<shortsha>` and return at once, printing the unit, the log path and the exit path. The unit SHALL fetch the branch, check out the sha detached, clean the clone except `deps` and `_build`, run `mix deps.get` and `mix prepush`, write the output to `prepush-<shortsha>.log` and the chain's status to `prepush-<shortsha>.exit`. On a host with no queue configured, a start while a `lagrange-prepush-*` unit of the account is active SHALL be refused naming that unit; with a queue configured (`PREPUSH_QUEUE`), the start SHALL be enqueued and started when a seat frees, never refused (`deployment/FR-361`). `lagrange-prepush --wait SHORTSHA` SHALL block until the exit file exists, print the log's failing lines when the code is not 0, and exit with that code.

#### Scenario: the converge prepares the account {#deployment/FR-256/S1}
- **GIVEN** a repository row marked `prepush: true` that `dev1` works in, and a mirror holding a branch
- **WHEN** the loop play converges, and then converges again
- **THEN** the helper is installed, `dev1`'s settings file names its clone, logs, engine socket and `lagrange-as`, the clone exists, and the second converge reports no change; an account without such a repository gets no settings file

#### Scenario: a start returns at once with the paths and the unit runs the chain {#deployment/FR-256/S2}
- **GIVEN** the converged account and a branch on the mirror
- **WHEN** `lagrange-prepush BRANCH` runs
- **THEN** it prints the unit `lagrange-prepush-<shortsha>`, the log and the exit path, the unit was started with the clone as its working directory and the engine socket in its environment, and the log shows the fetch, the detached checkout of the branch's sha, `mix deps.get` and `mix prepush` in that order, and the exit file holds 0

#### Scenario: a second concurrent run is refused {#deployment/FR-256/S3}
- **GIVEN** a host with no queue configured, and a `lagrange-prepush-*` unit of the account is active
- **WHEN** `lagrange-prepush BRANCH` runs
- **THEN** it exits non-zero naming the active unit and starts nothing

#### Scenario: wait returns the recorded code and names the failing lines {#deployment/FR-256/S4}
- **GIVEN** a run whose `mix prepush` fails
- **WHEN** `lagrange-prepush --wait SHORTSHA` runs
- **THEN** it exits with the recorded code and prints the log's failing lines, and for a passing run exits 0

### Requirement: `deployment/FR-317` - the prepush seat count binds every start

`lagrange-prepush` SHALL hold a lock from reading the active units to starting its own, and SHALL count every active `lagrange-prepush-*` unit, whatever seat it records and whoever started it, `lagrange-green` included. On a host with no queue configured, a start while that count is `PREPUSH_SEATS` or more SHALL be refused, naming the running units, and SHALL start nothing, so starts that arrive together never run more units than seats. With a queue configured, such a start SHALL be enqueued and started when a seat frees, never refused (`deployment/FR-361`).

#### Scenario: units with no recorded seat fill the seats {#deployment/FR-317/S1}
- **GIVEN** a host with no queue configured, `PREPUSH_SEATS=2` and two active prepush units that record no seat
- **WHEN** a start arrives
- **THEN** it is refused naming `all 2 seats` and `systemd-run` is not called

#### Scenario: starts that arrive together stay within the seats {#deployment/FR-317/S2}
- **GIVEN** `PREPUSH_SEATS=2` and three starts of different branches at once
- **WHEN** they all run
- **THEN** exactly two start a unit and one is refused

#### Scenario: a stale start lock is taken over {#deployment/FR-317/S3}
- **GIVEN** a start lock left by a holder that is gone: a dead pid, or no pid and older than a minute
- **WHEN** a start arrives
- **THEN** it takes the lock and starts its unit
