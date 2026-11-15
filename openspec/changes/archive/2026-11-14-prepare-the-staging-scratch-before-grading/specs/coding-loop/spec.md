## ADDED Requirements

### Requirement: `coding-loop/FR-320` - the staging gate prepares its scratch worktree and records no verdict for a run that graded nothing

Before `prepush` runs in the scratch worktree of `coding-loop/FR-045`, the
runner SHALL prepare that worktree as it prepares a loop worktree: the
product's `assets/node_modules`, then `mix deps.get`, `mix compile` and
`mix gatehouse.githooks` under `MIX_ENV=test`. When the preparation fails,
or the `prepush` run names no failing step (it ended before any step ran, or
ended `environment` per `testing/FR-1059`), the runner SHALL record no
verdict for the head's tree, SHALL record a `staging_not_graded` event with
the commit and the reason, and the watch SHALL wait with that reason, naming
the failed command and its output's last line. The next try of the same head
SHALL come no sooner than 5 minutes after the last one, doubling with each
further try up to 60 minutes. Such a wait SHALL set no hold and open no
inbox item.

#### Scenario: a fresh scratch worktree is prepared {#coding-loop/FR-320/S1}
- **GIVEN** a head with no `prepush` verdict and no scratch worktree, and a gate that fails before any step when `deps/` is absent
- **WHEN** the watch reads the base
- **THEN** `mix deps.get`, `mix compile` and `mix gatehouse.githooks` run under `MIX_ENV=test` in the scratch worktree before the gate, the `ok` verdict is recorded and the head deploys

#### Scenario: a failed preparation {#coding-loop/FR-320/S2}
- **GIVEN** a head with no `prepush` verdict and a `mix deps.get` that exits 1
- **WHEN** the watch reads the base, then again a minute later, then six minutes after the first read
- **THEN** the first read waits naming `mix deps.get` and its last line with no verdict, hold or item; the second runs nothing and names the next try; the third prepares, grades and deploys

#### Scenario: a gate run that ends before any step {#coding-loop/FR-320/S3}
- **GIVEN** a prepared scratch worktree whose gate exits 1 printing no step
- **WHEN** the watch reads the base
- **THEN** no verdict is recorded and the wait names "before any step" and the gate's last line
