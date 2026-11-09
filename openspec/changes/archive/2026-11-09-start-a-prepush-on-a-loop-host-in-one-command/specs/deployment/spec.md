## ADDED Requirements

### Requirement: `deployment/FR-256` - a loop account starts and awaits a prepush run with one command

For each account whose row works in a repository marked `prepush: true`, the loop_host play SHALL install `/usr/local/bin/lagrange-prepush`, write the account's `~/.config/lagrange/prepush.env` from the row, the role's variables and the account's uid, and clone the repository's mirror to the account's prepush directory when it is missing. `lagrange-prepush BRANCH [SHA]`, run by the account, SHALL start the transient user unit `lagrange-prepush-<shortsha>` and return at once, printing the unit, the log path and the exit path. The unit SHALL fetch the branch, check out the sha detached, clean the clone except `deps` and `_build`, run `mix deps.get` and `mix prepush`, write the output to `prepush-<shortsha>.log` and the chain's status to `prepush-<shortsha>.exit`. A start while a `lagrange-prepush-*` unit of the account is active SHALL be refused naming that unit. `lagrange-prepush --wait SHORTSHA` SHALL block until the exit file exists, print the log's failing lines when the code is not 0, and exit with that code.

#### Scenario: the converge prepares the account {#deployment/FR-256/S1}
- **GIVEN** a repository row marked `prepush: true` that `dev1` works in, and a mirror holding a branch
- **WHEN** the loop play converges, and then converges again
- **THEN** the helper is installed, `dev1`'s settings file names its clone, logs, engine socket and `lagrange-as`, the clone exists, and the second converge reports no change; an account without such a repository gets no settings file

#### Scenario: a start returns at once with the paths and the unit runs the chain {#deployment/FR-256/S2}
- **GIVEN** the converged account and a branch on the mirror
- **WHEN** `lagrange-prepush BRANCH` runs
- **THEN** it prints the unit `lagrange-prepush-<shortsha>`, the log and the exit path, the unit was started with the clone as its working directory and the engine socket in its environment, and the log shows the fetch, the detached checkout of the branch's sha, `mix deps.get` and `mix prepush` in that order, and the exit file holds 0

#### Scenario: a second concurrent run is refused {#deployment/FR-256/S3}
- **GIVEN** a `lagrange-prepush-*` unit of the account is active
- **WHEN** `lagrange-prepush BRANCH` runs
- **THEN** it exits non-zero naming the active unit and starts nothing

#### Scenario: wait returns the recorded code and names the failing lines {#deployment/FR-256/S4}
- **GIVEN** a run whose `mix prepush` fails
- **WHEN** `lagrange-prepush --wait SHORTSHA` runs
- **THEN** it exits with the recorded code and prints the log's failing lines, and for a passing run exits 0
