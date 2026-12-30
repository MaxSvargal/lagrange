## ADDED Requirements

### Requirement: `landing/FR-010` - a landing passes the hooks whatever clone it runs in

`mix gatehouse.hotfix.land`, `mix lagrange.ship`, `mix lagrange.land --batch` and `mix gatehouse.lane.push` SHALL set `core.hooksPath` of the clone they work in to gatehouse's hooks. Before its push `mix gatehouse.hotfix.land` SHALL run the commit hook's guards over the whole range it pushes, and a red SHALL stop the push and name its finding.

#### Scenario: a fresh clone gets its hooks {#landing/FR-010/S1}
- **GIVEN** a clone with no `core.hooksPath`
- **WHEN** a branch lands from it
- **THEN** the clone's `core.hooksPath` names gatehouse's hooks

#### Scenario: a range no hook has seen {#landing/FR-010/S2}
- **GIVEN** a branch whose commit the commit hook would have refused
- **WHEN** the batch lands
- **THEN** the guards name it and `main` stays without it

### Requirement: `landing/FR-011` - a dry run answers for each branch, and a red branch stays out

`mix gatehouse.hotfix.land BRANCH... --dry-run` SHALL merge and prove the branches as a landing does, push nothing, and print one line per branch: merged with its commit count and the tests that cover it, in conflict with its files, red with its step, or held by `main`. When a batch is red, each branch SHALL be merged and proved by itself, a red one SHALL be left out and named, and the others SHALL land. A branch whose every commit is on `main` by patch id SHALL count as held.

#### Scenario: one line per branch {#landing/FR-011/S1}
- **GIVEN** a branch with a test, one without, and one in conflict
- **WHEN** the dry run ends
- **THEN** each has its line and `main` did not move

#### Scenario: a red branch stays out {#landing/FR-011/S2}
- **GIVEN** two branches, one of which is red in a static check
- **WHEN** the batch lands
- **THEN** `main` holds the green one, and the red one is named with its step

#### Scenario: a branch on main under another hash {#landing/FR-011/S3}
- **GIVEN** a branch whose commit was cherry-picked onto `main`
- **WHEN** the batch reads it
- **THEN** it is named as held and not merged
