## ADDED Requirements

### Requirement: `testing/FR-1226` - the refusal for a gate with no recorded pass names the unwrapped alias

When `mix gatehouse.passed GATE COMMIT` finds no recorded pass and the
project's `mix.exs` defines an alias named `GATE` whose steps do not end
with `gatehouse.passed.record GATE` and hold no `gatehouse.run GATE`, the
message SHALL say that the alias runs steps but records no pass, SHALL name
the `mix.exs` line where the alias starts, and SHALL name the step to
append. The exit status SHALL stay 1. With no such alias the message SHALL
be the one of `testing/FR-940`.

#### Scenario: an unwrapped alias is named {#testing/FR-1226/S1}
- **GIVEN** a project whose `mix.exs` defines `prepush: ["test", "format --check-formatted"]` on line 12 and no ledger
- **WHEN** `mix gatehouse.passed prepush HEAD` runs
- **THEN** it exits 1 and the message names `mix.exs:12` and `gatehouse.passed.record prepush`

#### Scenario: no alias keeps the old message {#testing/FR-1226/S2}
- **GIVEN** a project with no alias named `prepush` and no ledger
- **WHEN** the same command runs
- **THEN** it exits 1 with the message of `testing/FR-940` and no mention of an alias

### Requirement: `testing/FR-1227` - `Gatehouse.GateAlias.wrap/2` makes a green alias run record its pass

`Gatehouse.GateAlias.wrap(gate, steps)` SHALL return `steps` followed by
`"gatehouse.passed.record <gate>"`. A Mix alias stops at its first failing
step, so the record step SHALL run only after every step passed; on a dirty
tree it SHALL fail as `testing/FR-1191` does, and the failure SHALL name
that the steps passed and the pass was not recorded.

#### Scenario: a green wrapped run is found by the hook {#testing/FR-1227/S1}
- **GIVEN** a clean repository whose `prepush` alias is `GateAlias.wrap(:prepush, ["help"])`
- **WHEN** `mix prepush` runs and then `mix gatehouse.passed prepush HEAD`
- **THEN** both exit 0

#### Scenario: a red step records nothing {#testing/FR-1227/S2}
- **GIVEN** the same alias with a first step that fails
- **WHEN** `mix prepush` runs
- **THEN** it exits 1 and `_build/prepush.passed` holds no row

### Requirement: `testing/FR-1228` - hook setup warns about an unwrapped gate alias

`mix gatehouse.githooks` and `mix gatehouse.install` SHALL print the finding
of `testing/FR-1226` for each alias named `prepush` or `precommit` that is
unwrapped, and SHALL still exit 0.

#### Scenario: setup names the alias {#testing/FR-1228/S1}
- **GIVEN** a project with an unwrapped `prepush` alias
- **WHEN** `mix gatehouse.githooks` runs
- **THEN** its output names the `mix.exs` line and the step to append, and it exits 0
