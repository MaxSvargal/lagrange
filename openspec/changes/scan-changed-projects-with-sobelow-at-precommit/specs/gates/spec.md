## ADDED Requirements

### Requirement: `gates/FR-006` - precommit scans the changed projects with Sobelow

The built-in `:sobelow` step SHALL plan itself from the changed paths,
whatever planner the project names. A project under `sobelow:
[projects:]` is changed when a changed path lies under its directory
and outside its `test/`, `deps/` and `_build/`; an edit to its
`.sobelow-skips.tsv` counts. With no changed project the step SHALL be
`unaffected` and start no scan. With at least one and at most the cap
(`sobelow: [precommit_cap:]`, 4 when unset) it SHALL scan those
projects alone, side by side, and judge their findings as a whole scan
does (`testing/FR-946`). With more changed projects than the cap it
SHALL scan none, SHALL report `warned`, naming each changed project and
`mix prepush` as the gate that scans them, and SHALL NOT fail. `mix
prepush` and `mix precommit --all` SHALL scan every project. Lagrange's
own `precommit` and `prepush` SHALL both list the step.

#### Scenario: one changed project is scanned alone {#gates/FR-006/S1}
- **GIVEN** a fixture root with `sobelow: [projects: "apps/*"]` and projects `apps/a`, `apps/b` and `apps/c`, each holding one finding no skip row names
- **WHEN** `mix precommit` runs with `apps/a/lib/a.ex` the only changed path
- **THEN** the `sobelow` step fails naming the finding in `apps/a`, and no scan of `apps/b` or `apps/c` started

#### Scenario: a diff that touches no scanned file {#gates/FR-006/S2}
- **GIVEN** the fixture of S1
- **WHEN** `mix precommit` runs with `apps/a/test/a_test.exs` and `docs/notes.md` the only changed paths
- **THEN** the `sobelow` step is `unaffected` and no scan started

#### Scenario: a skip table edit scans its project {#gates/FR-006/S3}
- **GIVEN** the fixture of S1 where a row of `apps/b/.sobelow-skips.tsv` skips `apps/b`'s finding, and the commit removes that row
- **WHEN** `mix precommit` runs with `apps/b/.sobelow-skips.tsv` the only changed path
- **THEN** the `sobelow` step scans `apps/b` alone and fails naming the finding the row skipped

#### Scenario: more changed projects than the cap {#gates/FR-006/S4}
- **GIVEN** a fixture root with five projects under `apps/*`, no `precommit_cap:` and a change under each project's `lib/`
- **WHEN** `mix precommit` runs
- **THEN** the `sobelow` step reports `warned`, naming the five projects and `mix prepush`, no scan started, and the gate does not fail on the step

#### Scenario: a whole run ignores the diff {#gates/FR-006/S5}
- **GIVEN** the fixture and the changed path of S1
- **WHEN** `mix prepush` runs, and then `mix precommit --all`
- **THEN** each run's `sobelow` step fails naming the findings of `apps/a`, `apps/b` and `apps/c`

#### Scenario: Lagrange lists the step in both gates {#gates/FR-006/S6}
- **WHEN** `Ops.Gates.list(:precommit)` and `Ops.Gates.list(:prepush)` are read
- **THEN** each holds exactly one step named `sobelow`
