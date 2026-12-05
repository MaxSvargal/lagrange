## ADDED Requirements

### Requirement: `verification/FR-1175` - no gate step is added while a step warns

`ops/baselines/gate_steps.tsv` SHALL hold one row per step name of
`Ops.Gates.list/1` for `precommit`, `prepush`, `openspec_check` and
`live`, and a tree guard run by `tree_guards` and by `gates.check` SHALL
fail when the file and the list differ. While
`openspec/changes/end-every-gate-warning/` exists, the guard SHALL fail
a tree whose rows added against the merge base outnumber its rows
removed, unless each added name beyond the removed count appears as
`step:` in the `gate_incident:` list of an open change's
`.openspec.yaml`, with a `log:` path inside that change that exists and
names a host, a commit and a time. The failure SHALL name each added
step and say to remove a step or cite an incident. Once the directory
is gone, the guard SHALL check only that the file matches the list.

#### Scenario: a step added with nothing removed {#verification/FR-1175/S1}
- **GIVEN** a fixture tree whose base lists steps `a` and `b`, and a diff that adds step `c` to `Ops.Gates` and its row, with the freeze change open
- **WHEN** the guard runs
- **THEN** it fails naming `c` and saying to remove a step or cite an incident in `gate_incident:`

#### Scenario: an incident cited {#verification/FR-1175/S2}
- **GIVEN** the fixture of S1, and an open change whose `.openspec.yaml` holds `gate_incident: [{step: c, log: evidence/prepush.log}]` and whose log names a host, a commit and a time
- **WHEN** the guard runs
- **THEN** it passes

#### Scenario: a step replaced {#verification/FR-1175/S3}
- **GIVEN** the fixture of S1, where the diff also removes step `b` and its row
- **WHEN** the guard runs
- **THEN** it passes

#### Scenario: a cited log that is missing {#verification/FR-1175/S4}
- **GIVEN** the fixture of S2 with the log file deleted
- **WHEN** the guard runs
- **THEN** it fails naming `c` and the missing log path

#### Scenario: the freeze over {#verification/FR-1175/S5}
- **GIVEN** the fixture of S1 with `openspec/changes/end-every-gate-warning/` removed
- **WHEN** the guard runs
- **THEN** it passes, and it still fails when `c` is in `Ops.Gates` and not in the file

### Requirement: `verification/FR-1176` - a warning has an owner and an end

A `Gatehouse.Step` that can end `warned` SHALL declare `warns:` with
the id of the change that ends the warning and a date. A warned
step's text SHALL end with that change and date. In `prepush` and
`openspec.check`, a warned step SHALL end `failed` when it declares no
`warns:`, when its date has passed, or when its change is neither open
nor archived; the failure SHALL name the step and the reason. In
`precommit` a warned step SHALL stay `warned`, and so SHALL a step keyed
on the actor (`testing/FR-1343`) in every gate, whose warning is a
non-agent's report, and a step declaring `warns: :report`, whose
requirement makes its warning a standing report (`deps.audit`,
`testing/FR-297`). `mix gatehouse.brief
--gates` SHALL print each step's `warns:`.

#### Scenario: before the date {#verification/FR-1176/S1}
- **GIVEN** a fixture step that returns `{:warned, "x"}` and declares `warns: [change: "pay-x", until: ~D[2026-12-01]]`, an open change `pay-x`, and the date 2026-11-20
- **WHEN** a `prepush` run of the fixture runs it
- **THEN** the step ends `warned`, its text ends with `pay-x` and `2026-12-01`, and the run passes

#### Scenario: past the date {#verification/FR-1176/S2}
- **GIVEN** the fixture of S1 and the date 2026-12-02
- **WHEN** a `prepush` run runs it
- **THEN** the step ends `failed` naming the date, and the run fails

#### Scenario: no owner {#verification/FR-1176/S3}
- **GIVEN** a fixture step that returns `{:warned, "x"}` with no `warns:`
- **WHEN** an `openspec.check` run of the fixture runs it
- **THEN** the step ends `failed` saying it names no change and no date

#### Scenario: the commit gate keeps warning {#verification/FR-1176/S4}
- **GIVEN** the fixtures of S2 and S3
- **WHEN** a `precommit` run runs them
- **THEN** both end `warned` and the run passes

#### Scenario: an unknown change {#verification/FR-1176/S5}
- **GIVEN** the fixture of S1 with no change `pay-x` open or archived
- **WHEN** a `prepush` run runs it
- **THEN** the step ends `failed` naming `pay-x`

#### Scenario: a step keyed on the actor or a standing report {#verification/FR-1176/S6}
- **GIVEN** a fixture step with `actor: true` that returns `{:warned, "x"}` with no `warns:`, a fixture step with `warns: :report` that returns the same, and the date 2026-12-02
- **WHEN** a `prepush` or `openspec.check` run of the fixture runs it
- **THEN** each step ends `warned` and the run passes, the same step without `actor: true` ends `failed`, and `deps.audit` declares `warns: :report`
