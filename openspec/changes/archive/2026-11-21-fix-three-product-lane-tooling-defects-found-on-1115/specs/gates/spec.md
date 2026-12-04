## ADDED Requirements

### Requirement: `testing/FR-1295` - the trial merge has the lane's node_modules

`mix gatehouse.handback` SHALL clone into the throwaway worktree of
`testing/FR-1034`, at the same relative path and the same way it clones
`deps`, each `node_modules` directory of the lane's checkout that sits
beside a `package.json` the lane tracks, before it runs the whole-tree
checks. When the lane tracks `assets/package.json`, the directory a
lane's setup installs, and has no `assets/node_modules`, the hand-back
SHALL exit non-zero before the merge with one finding naming `assets`
and saying the lane's setup installs it, and SHALL run no check. A
tracked `package.json` elsewhere without `node_modules` beside it SHALL
be skipped.

#### Scenario: the trial worktree gets node_modules {#testing/FR-1295/S1}
- **GIVEN** a fixture lane that tracks `assets/package.json` and holds `assets/node_modules/x/index.js`, and a whole-tree check that fails when `assets/node_modules` is missing
- **WHEN** `mix gatehouse.handback` runs
- **THEN** the check passes, the trial worktree held `assets/node_modules/x/index.js`, and the lane's `assets/node_modules` is unchanged

#### Scenario: a lane without node_modules is told so up front {#testing/FR-1295/S2}
- **GIVEN** the fixture lane of S1 with no `assets/node_modules`
- **WHEN** `mix gatehouse.handback` runs
- **THEN** it exits non-zero with one finding naming `assets` and the lane's setup, no merge is made and no check runs

#### Scenario: a checkout with no package.json is unaffected {#testing/FR-1295/S3}
- **GIVEN** a fixture lane that tracks no `package.json`
- **WHEN** `mix gatehouse.handback` runs
- **THEN** it behaves as `testing/FR-1034/S3` states, and the trial worktree holds no `node_modules`
