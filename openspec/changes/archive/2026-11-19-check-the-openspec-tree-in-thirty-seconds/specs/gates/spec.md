## ADDED Requirements

### Requirement: `gates/FR-027` - a step over its time budget warns

A `Gatehouse.Step` SHALL take an optional `budget_s`, and
`Gatehouse.Gates.run/2` an optional `budget_s:` for the whole run. When a
step with a budget ends after running longer than its budget, the gate
SHALL print one line `budget: <step> took <seconds> s, over its <budget> s
budget`, and the step's status SHALL stay the one its run gave. When the
steps of a run with a total budget took longer, from the first start to
the last end, the summary SHALL print `budget: <gate> took <seconds> s,
over its <budget> s budget`. A step or run with no budget, or within it,
SHALL print no `budget:` line.

#### Scenario: a slow step warns and keeps its status {#gates/FR-027/S1}
- **GIVEN** a step with `budget_s: 1` whose run passes after 1.5 s
- **WHEN** the gate runs it
- **THEN** the output holds `budget: <step> took 1.5 s, over its 1 s budget` and the step's result is `:ok`

#### Scenario: a step within its budget is silent {#gates/FR-027/S2}
- **GIVEN** a step with `budget_s: 5` whose run passes at once, and a step with no budget that takes 1.5 s
- **WHEN** the gate runs them
- **THEN** the output holds no `budget:` line

#### Scenario: a run over its total budget says so {#gates/FR-027/S3}
- **GIVEN** a run with `budget_s: 1` of two steps of 0.8 s each, one after the other
- **WHEN** the gate reports it
- **THEN** the summary holds a `budget:` line naming the gate, its time and the 1 s budget, and neither step has a `budget:` line

### Requirement: `gates/FR-028` - `mix openspec.check` runs within 30 seconds

`mix openspec.check` SHALL give each of its steps a budget of 5 s and its
run a budget of 30 s (`gates/FR-027`). The steps that read the tree and
write nothing SHALL run side by side. Within one run, the loaded
OpenSpec tree, the tracked file list and the module definitions of the
source directories SHALL each be computed once and shared by every check
that reads them. On `main`, on the
14-CPU development machine at a load average of 30 or more, `mix
openspec.check --all` SHALL finish in 30 s of wall clock or less, the boot
and the compile check of an unchanged build included, with no step over
5 s, and the measurement SHALL be recorded in `docs/agents/measurements.md`.

#### Scenario: every step carries the budget {#gates/FR-028/S1}
- **GIVEN** the steps `Ops.Gates.steps(:openspec_check)` returns
- **WHEN** they are read
- **THEN** each has `budget_s: 5`, the run is given `budget_s: 30`, and every step that runs a `Gatehouse.Check` starts with no step before it to wait on

#### Scenario: shared inputs are read once per run {#gates/FR-028/S2}
- **GIVEN** one memoized run in which `Gatehouse.OpenSpec.SpecRefs` reads the definitions of a fixture tree
- **WHEN** a module file is added to the tree and `Gatehouse.OpenSpec.DependencyMet` then reads the definitions in the same run
- **THEN** both checks see the same definitions, without the added module, and a new run sees it

### Requirement: `gates/FR-029` - a glob ref is matched against the tracked paths

`Gatehouse.OpenSpec.SpecRefs` SHALL resolve a path ref holding `*`, `?` or
`{a,b}` by matching it against the tracked files and their directories
that it read once with `git ls-files`, with the meaning `Path.wildcard/1`
gives the glob, and SHALL read no directory of the work tree to do so. It
SHALL resolve each distinct ref, a baseline row included, once per run.

#### Scenario: a glob matching a tracked file resolves {#gates/FR-029/S1}
- **GIVEN** a fixture tree `<fx>` tracking `<fx>/packages/demo/lib/demo/thing.ex` and specs naming `<fx>/packages/*/lib/**/*.ex` and `<fx>/packages/demo/{lib,test}/`
- **WHEN** `spec refs` runs
- **THEN** neither ref is a finding

#### Scenario: a glob matching only an untracked file names nothing {#gates/FR-029/S2}
- **GIVEN** a fixture tree `<fx>` whose tracked top directory `<fx>/packages/` holds an untracked file `<fx>/packages/demo/tmp/run.log` and a spec naming `<fx>/packages/*/tmp/*.log`
- **WHEN** `spec refs` runs
- **THEN** it reports `<fx>/packages/*/tmp/*.log` as naming nothing in the tree

#### Scenario: a wildcard does not match a dot file {#gates/FR-029/S3}
- **GIVEN** a fixture tree `<fx>` tracking only `<fx>/packages/demo/.formatter.exs` under `<fx>/packages/demo/` and a spec naming `<fx>/packages/demo/*.exs`
- **WHEN** `spec refs` runs
- **THEN** it reports the ref, as `Path.wildcard/1` matches no dot file with `*`
