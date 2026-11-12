## ADDED Requirements

### Requirement: `testing/FR-1210` - the handback's workstation run takes no heavy slot

When `.gatehouse.exs` names a loop host for handbacks, `mix gatehouse.handback`
SHALL run in the trial-merge worktree only the checks that do not take the
heavy-run slot of `testing/FR-935`, and SHALL NOT take that slot or run the
canary. It SHALL print the heavy tiers it left to the host.

#### Scenario: no slot is taken {#testing/FR-1210/S1}
- **GIVEN** a configured loop host and a committed lane
- **WHEN** `mix gatehouse.handback` runs on the workstation
- **THEN** the heavy-run port stays free throughout the run, the canary does not run, and the output lists the heavy tiers left to the host

#### Scenario: no host configured {#testing/FR-1210/S2}
- **GIVEN** no loop host in `.gatehouse.exs`
- **WHEN** `mix gatehouse.handback` runs
- **THEN** it runs the whole prepush gate locally as before

### Requirement: `testing/FR-1211` - the handback's heavy tiers run on the loop host

The handback SHALL start `lagrange-prepush BRANCH SHA` on the configured host
for the merged commit, wait for its exit file, run `mix gatehouse.passed.import
prepush SHA --from TARGET:PATH`, and record the verdict `ok` only when the
local checks and the imported pass both passed. When the host cannot be
reached or does not hold the commit, it SHALL record `pending-heavy` and print
the commands that finish the run.

#### Scenario: both halves pass {#testing/FR-1211/S1}
- **GIVEN** a host seam whose prepush exits 0 and whose pass imports
- **WHEN** the handback runs
- **THEN** the verdict under the merged tree is `ok`

#### Scenario: the host is down {#testing/FR-1211/S2}
- **GIVEN** a host seam that refuses to connect
- **WHEN** the handback runs
- **THEN** the verdict is `pending-heavy` and the output names `lagrange-prepush` and `mix gatehouse.passed.import` with the commit
