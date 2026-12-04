## ADDED Requirements

### Requirement: `testing/FR-1540` - install lists the fleet's check hosts

`mix gatehouse.seat.install` SHALL ask the fleet for its check hosts through `mix host.fleet seats` when the repository has that task and add each seat to the user's seats file (`testing/FR-1444`) by name, keeping every seat already there. Where it cannot, it SHALL say why in one line and exit 0.

#### Scenario: a fresh workstation gets the check hosts {#testing/FR-1540/S1}
- **GIVEN** a workstation with no seats file and a fleet naming check host `check` for `lagrange`
- **WHEN** `mix gatehouse.seat.install` runs
- **THEN** the user's seats file names `check` for `lagrange`

#### Scenario: no fleet task leaves the install green {#testing/FR-1540/S2}
- **GIVEN** a repository with no `host.fleet` task and a seats file naming `mine`
- **WHEN** `mix gatehouse.seat.install` runs
- **THEN** it exits 0, names why no seat was added, and the file still names `mine`

### Requirement: `testing/FR-1513` - a workstation heavy run is routed like a loop host's

A heavy run on a workstation seat that lists remote seats SHALL be decided by `Gatehouse.HeavyRun.Route.decide/4` and, when a remote seat finishes first, sent to it as a `lagrange-lane-gate REPO GATE < BUNDLE` run.

#### Scenario: an overloaded workstation sends a prepush to the check host {#testing/FR-1513/S1}
- **GIVEN** a seat `mac` at load 20 over a ceiling of 14 and a check host at load 5 of 32 CPUs, both with a known prepush duration
- **WHEN** `mix gatehouse.heavy -- mix prepush` is enqueued on `mac`
- **THEN** the route line names the check host and the run is bundled to it

#### Scenario: no seats keeps the run local {#testing/FR-1513/S2}
- **GIVEN** a workstation with no seats listed
- **WHEN** a heavy run is enqueued
- **THEN** it runs on the workstation and no `ssh` starts

### Requirement: `testing/FR-1514` - a routed run's verdict is recorded on its tree

When a routed run ends on a remote seat, `Gatehouse.HeavyRun.Remote.run/2` SHALL record its verdict, `ok` or `failed` with the seat's name, on the tree the host ran, for any gate and for a clean or a dirty tree. A run whose connection was lost SHALL record none.

#### Scenario: a green dirty-tree prepush leaves a verdict {#testing/FR-1514/S1}
- **GIVEN** a working tree with uncommitted changes, routed to a seat that exits 0
- **WHEN** the run ends
- **THEN** `Gatehouse.Verdicts.fetch/3` returns `ok` for the host's tree with the seat's name

#### Scenario: a lost connection records nothing {#testing/FR-1514/S2}
- **GIVEN** a routed run whose `ssh` exits 255 after the run started
- **WHEN** the run ends
- **THEN** no verdict is recorded
