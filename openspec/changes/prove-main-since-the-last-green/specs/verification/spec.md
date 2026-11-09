## ADDED Requirements

### Requirement: `verification/FR-1180` — a gate run since a ref is scoped by the paths changed since it

`mix gatehouse.run GATE --since REF`, and `mix prepush --since REF` through
the alias, SHALL scope every step of a gate other than `precommit` by the
paths changed between the commit REF names and the working tree, committed
or not, as `precommit` scopes them by its diff: a step whose `paths:` or
planner the changed paths cannot reach SHALL end `unaffected`, and a
content-read step SHALL read the changed files only. The diff SHALL start
at the commit REF names, never at an upstream of REF. The run SHALL run
every step whole, and say why, when REF names no commit, REF is no
ancestor of HEAD, the diff cannot be read, or a changed path is
`.gatehouse.exs` or a file `tests: [globals:]` names. A run scoped this way
SHALL record no commit pass in the gate's ledger, so `mix gatehouse.passed`
and `mix gatehouse.passed.import` never take it for a whole run; a run
that fell back to whole SHALL record its pass as a run without `--since`
does. Without `--since` the gate SHALL run as before.

#### Scenario: steps the changed paths do not reach are unaffected {#verification/FR-1180/S1}
- **GIVEN** a repository at commit G with a step scoped to `lib/**` and a whole step, and a commit after G that changes `notes.md`
- **WHEN** `prepush --since G` runs
- **THEN** only the whole step runs, the output names one changed path, and no prepush pass is recorded for HEAD; after a commit that changes `lib/a.ex` both steps run, and a branch named for G whose upstream HEAD holds gives the same result

#### Scenario: a changed global runs every step whole {#verification/FR-1180/S2}
- **GIVEN** a repository at commit G and a commit after G that changes `mix.lock`, `config/runtime.exs` or `.gatehouse.exs`
- **WHEN** `prepush --since G` runs
- **THEN** every step runs, the output says every step runs whole and names the changed file, and the pass is recorded

#### Scenario: a ref that is no ancestor runs every step whole {#verification/FR-1180/S3}
- **GIVEN** a REF on a side branch HEAD does not hold, or a REF that names no commit
- **WHEN** `prepush --since REF` runs
- **THEN** every step runs and the output says REF is no ancestor of HEAD
