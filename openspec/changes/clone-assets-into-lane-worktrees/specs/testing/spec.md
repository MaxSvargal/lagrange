## ADDED Requirements

### Requirement: `testing/FR-1184` - a prepared worktree has the checkout's asset dependencies

A worktree that `mix gatehouse.lane.new` or the coding loop prepares for gates
SHALL hold `assets/node_modules`. When the source checkout has
`assets/node_modules`, it SHALL be cloned in, copy-on-write where the OS allows.
When it has none and the new tree holds `assets/package-lock.json`, `npm ci`
SHALL run in its `assets`. A missing `npm` or a failed install SHALL be reported
as a note and SHALL NOT fail the preparation.

#### Scenario: cloned from the checkout {#testing/FR-1184/S1}
- **GIVEN** a checkout holding `assets/node_modules`
- **WHEN** `mix gatehouse.lane.new one` runs
- **THEN** the lane's `assets/node_modules` is a directory of its own with the checkout's contents

#### Scenario: installed when the checkout has none {#testing/FR-1184/S2}
- **GIVEN** a checkout without `assets/node_modules` and a tree holding `assets/package-lock.json`
- **WHEN** `mix gatehouse.lane.new one` runs
- **THEN** `npm ci` ran in the lane's `assets`

#### Scenario: no npm {#testing/FR-1184/S3}
- **GIVEN** no `npm` on the path and a tree holding `assets/package-lock.json`
- **WHEN** the worktree is prepared
- **THEN** a note names `assets`, the worktree is created and the preparation goes on

#### Scenario: the loop's worktrees {#testing/FR-1184/S4}
- **GIVEN** a loop checkout holding `assets/node_modules`
- **WHEN** the loop adds a change's worktree
- **THEN** the worktree's `assets/node_modules` is a clone of it
