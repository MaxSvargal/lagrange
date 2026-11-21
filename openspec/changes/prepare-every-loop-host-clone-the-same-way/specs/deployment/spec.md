## ADDED Requirements

### Requirement: `deployment/FR-515` - every loop-host clone is prepared for a gate the same way

Before a gate runs in a clone on the loop host, and when the clone is
restored after it, `lagrange-lane-gate`, `lagrange-prepush --refresh` and
`lagrange-rehearse` SHALL prepare it with `lagrange-clone-prepare CLONE`.
The script SHALL remove the untracked files while keeping `deps`, `_build`
and every `node_modules` directory. It SHALL run `MIX_ENV=test mix
deps.get`. For each tracked `package-lock.json` outside `deps/` whose
content differs from its last good `npm ci`, recorded in a stamp under the
clone's `.git`, it SHALL run `npm ci` beside it. It SHALL then run `mix
gatehouse.prepare` (`testing/FR-1461`). A step that fails SHALL be named
in the run's log with the end of its output, SHALL leave no stamp, and the
gate SHALL still run.

#### Scenario: the seat keeps a product's node_modules {#deployment/FR-515/S1}
- **GIVEN** a seat clone of a fixture product with `apps/web/assets/package-lock.json` and an installed `apps/web/assets/node_modules`, and a stamp matching that lock
- **WHEN** `lagrange-lane-gate app precommit` runs a bundle that changes `lib/a.ex`
- **THEN** `apps/web/assets/node_modules` is still present, `npm ci` did not run, and the stub `mix` log shows `deps.get` under `MIX_ENV=test` and then `gatehouse.prepare`

#### Scenario: a changed lock is installed {#deployment/FR-515/S2}
- **GIVEN** the same seat and a bundle that changes `apps/web/assets/package-lock.json`
- **WHEN** the lane gate runs it
- **THEN** `npm ci` ran in `apps/web/assets` before `gatehouse.prepare`, and the stamp holds the new lock's hash

#### Scenario: a failed step is named and the gate runs {#deployment/FR-515/S3}
- **GIVEN** a stub `npm` that exits 1
- **WHEN** the lane gate runs a bundle that changes the lock
- **THEN** the run's log names `npm ci` in `apps/web/assets` with the stub's output, no stamp is written, and `mix precommit` still ran

#### Scenario: the prepush refresh and the rehearsal use the same script {#deployment/FR-515/S4}
- **GIVEN** stubs on the path recording each call of `lagrange-clone-prepare`
- **WHEN** `lagrange-prepush --refresh SHA` and `lagrange-rehearse` each run once
- **THEN** each called `lagrange-clone-prepare` with its clone before its gate

### Requirement: `deployment/FR-516` - a seat's precommit judges the bundle's diff

A precommit run by `lagrange-lane-gate` SHALL run with `GATEHOUSE_BASE`
set to the bundle's base commit, the first prerequisite the bundle names.
A prepush and a step SHALL keep the base `deployment/FR-471` gives them.

#### Scenario: a two-file bundle over an older base {#deployment/FR-516/S1}
- **GIVEN** a mirror whose `main` is 30 commits past commit B, and a bundle `B..REF` whose tree changes two files
- **WHEN** `lagrange-lane-gate app precommit` runs it
- **THEN** the gate's environment has `GATEHOUSE_BASE=B`, and the stub precommit's diff names two files

#### Scenario: a prepush keeps the mirror's base {#deployment/FR-516/S2}
- **GIVEN** the same bundle
- **WHEN** `lagrange-lane-gate app prepush` runs it
- **THEN** the gate's environment sets no `GATEHOUSE_BASE`
