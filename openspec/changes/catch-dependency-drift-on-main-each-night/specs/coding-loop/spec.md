## ADDED Requirements

### Requirement: `coding-loop/FR-804` - a dependency bump gets a lane, and an inbox item only when it is red

`mix lagrange.loop deps_drift` SHALL read the candidates of
`testing/FR-1385` on the base tip and, for each one whose branch
`lane/deps-<package>-<version>` the server does not hold, open that lane
from the base tip, apply the bump (the lock's writer of `testing/FR-938`
with the package for an advisory, the requirement in `mix.exs` raised to
the release for a breaking release), commit it and run the lane's
precommit and prepush. It SHALL push every lane it committed to the server.
A lane whose gates pass SHALL record one `deps_bump` event with the package,
the version and `passed`, and SHALL open no inbox item. A lane whose bump,
commit or gate fails SHALL record the event with `failed` and open one inbox
item of kind `dependency` keyed `deps:<package>:<version>`, naming the
failing step and its log. A candidate whose branch the server holds SHALL
be skipped.

#### Scenario: a green bump opens a lane and no item {#coding-loop/FR-804/S1}
- **GIVEN** one advisory candidate and a bump whose precommit and prepush pass
- **WHEN** `mix lagrange.loop deps_drift` runs
- **THEN** the server holds `lane/deps-<package>-<version>` with one commit changing the lock, a `deps_bump` event records `passed`, and the inbox holds no `dependency` item

#### Scenario: a red bump opens an item {#coding-loop/FR-804/S2}
- **GIVEN** one breaking-release candidate whose prepush fails
- **WHEN** the command runs
- **THEN** the lane is pushed, the event records `failed`, and one inbox item of kind `dependency` keyed `deps:<package>:<version>` names the prepush and its log

#### Scenario: a lane the server holds is not opened again {#coding-loop/FR-804/S3}
- **GIVEN** the server already holds the candidate's lane branch
- **WHEN** the command runs again
- **THEN** it opens no lane, records no event and opens no item for that candidate
