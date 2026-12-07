## ADDED Requirements

### Requirement: `testing/FR-2053` - the step table opens with the compile that ran before the first step

A gate run by `Gatehouse.Gates` SHALL print, before its first step's row, a row named `deps compile` with the number of
apps under `_build/MIX_ENV/lib` whose compile manifest was written at or after the start of the gate's VM, and the
seconds from that start to the first step. With one app or more, the row SHALL name up to five of them and the count of
the rest. Its `gate_step` event SHALL carry `apps`, `seconds` and `names`. The row SHALL be `ok` unless
`testing/FR-2054` warns it, and SHALL never block the gate.

#### Scenario: a warm build shows zero {#testing/FR-2053/S1}
- **GIVEN** a build whose manifests all predate the VM's start
- **WHEN** the gate runs
- **THEN** its first row is `deps compile` with 0 apps and `ok`

#### Scenario: recompiled apps are counted and named {#testing/FR-2053/S2}
- **GIVEN** a build where `ash`, `spark` and the path package `gatehouse_openspec` have manifests written after the VM's
  start and 40 seconds passed before the first step
- **WHEN** the gate runs
- **THEN** the row counts 3 apps, names them and gives 40 seconds, and the `gate_step` event carries the same

### Requirement: `testing/FR-2054` - a cloned build of an unchanged lock recompiles no dependency

When `_build/.gatehouse-clone` exists and its lock hash equals the SHA-256 of the tree's `mix.lock`, the `deps compile`
row SHALL be `warned` when one or more of the apps it counts is built from `deps/`, with the line "N dependency apps
recompiled on a build cloned from SOURCE with the same mix.lock (ceiling 0)" naming them. Apps of the repository's own
path packages SHALL be counted and SHALL NOT make the row warned. Without the stamp, or with another lock hash, the row
SHALL NOT be warned. The gate's verdict SHALL NOT change for it.

#### Scenario: a dependency recompiled on a cloned build {#testing/FR-2054/S1}
- **GIVEN** a stamp whose lock hash equals the tree's `mix.lock`, and `ash` recompiled after the VM's start
- **WHEN** the gate runs
- **THEN** the row is `warned`, names `ash` and the stamp's source, and the gate's verdict is that of its steps

#### Scenario: a changed lock or a path package is not a finding {#testing/FR-2054/S2}
- **GIVEN** a stamp with another lock hash and `ash` recompiled, and then a stamp with the same hash and only the path
  package `gatehouse_openspec` recompiled
- **WHEN** the gate runs on each
- **THEN** both rows are `ok`
