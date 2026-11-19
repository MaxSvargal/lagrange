## ADDED Requirements

### Requirement: `coding-loop/FR-604` - each lock is refreshed within its requirements once a week

On the weekday `deps: [refresh_weekday:]` names (default Monday), the
nightly dependency command of `coding-loop/FR-567` SHALL run
`mix deps.update --all` with each tracked lock's writer, editing no
requirement. When no lock changed it SHALL record a `deps_refresh` event
with `unchanged` and open no lane. Otherwise it SHALL open one lane
`lane/deps-refresh-<ISO week>` from the base tip holding the changed locks,
run the lane's precommit and prepush, and push the lane; a red lane SHALL
also open one inbox item keyed `deps:refresh:<ISO week>`. A second run in
the same ISO week SHALL open nothing. With `refresh_weekday: nil` the
command SHALL run no refresh.

#### Scenario: a moved lock gets one lane {#coding-loop/FR-604/S1}
- **GIVEN** a repository whose lock holds a package one patch release behind the newest its requirement allows, and a run on the configured weekday
- **WHEN** the nightly command runs twice in that ISO week
- **THEN** the first run pushes one lane `lane/deps-refresh-<week>` whose diff touches only the lock, and the second opens nothing

#### Scenario: an unchanged lock opens nothing {#coding-loop/FR-604/S2}
- **GIVEN** a repository whose locks are already the newest their requirements allow
- **WHEN** the nightly command runs on the configured weekday
- **THEN** a `deps_refresh` event with `unchanged` is recorded and no lane or item is opened

#### Scenario: a red refresh opens one item {#coding-loop/FR-604/S3}
- **GIVEN** a refresh lane whose prepush fails at step `test`
- **WHEN** the command ends
- **THEN** the lane is pushed and one inbox item keyed `deps:refresh:<week>` names `test` and its log
