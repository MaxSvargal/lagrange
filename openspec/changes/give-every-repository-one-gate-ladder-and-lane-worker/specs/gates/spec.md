## ADDED Requirements

### Requirement: `gates/FR-014` - every repository has one four-rung ladder with the same names

A repository's gates SHALL be four rungs, in order `precommit`,
`prepush`, `land` and `nightly`, each a mix alias whose only command is
`gatehouse.run <rung>`. The gate configuration SHALL assign each step to
the rungs that run it, and a product using the preset of
`testing/FR-1032` SHALL get the preset's assignment. `mix
gatehouse.ladder` SHALL print one row per rung in that order with its
trigger (`commit hook`, `push hook`, `landing queue`, `schedule`), its
scope, its step count, its budget and its last measured wall time, or
`unmeasured`.

#### Scenario: the ladder printed {#gates/FR-014/S1}
- **GIVEN** a fixture repository with the four aliases and a ladder row for each rung
- **WHEN** `mix gatehouse.ladder` runs
- **THEN** it prints four rows, `precommit`, `prepush`, `land`, `nightly`, each with its trigger, scope, step count and budget

#### Scenario: a rung runs its own steps {#gates/FR-014/S2}
- **GIVEN** a gate configuration assigning step `a` to `land` only and step `b` to every rung
- **WHEN** `mix precommit` and then `mix land` run
- **THEN** the precommit table lists `b` and not `a`, and the land table lists both

#### Scenario: a preset product {#gates/FR-014/S3}
- **GIVEN** a product `.gatehouse.exs` holding only `use Gatehouse.Preset, :product`
- **WHEN** `mix gatehouse.ladder` runs in it
- **THEN** it prints four rungs with the preset's step counts and a non-zero count for each

### Requirement: `gates/FR-007` - each rung runs at its own scope

`precommit` SHALL run its steps on the staged diff and run only the
tests the diff touches. `prepush` SHALL run on the affected projects and
SHALL pass without running a test when the tree's verdict is recorded
in the record of `testing/FR-1033`. `land` SHALL run every step and the
whole suite once on the merged tree of a landing entry, and SHALL record
its verdict under that tree's hash, so a later `prepush` of the same tree
takes the fast path. `nightly` SHALL run every `land` step plus the canary
over the products and the mutation step, SHALL take the keyless full run
of `gates/FR-010` as its keyless suite and not run one of its own, and
SHALL write its rows to the catch ledger under the gate name `nightly`.

#### Scenario: precommit stays on the diff {#gates/FR-007/S1}
- **GIVEN** a fixture repository with two packages and a staged edit in one
- **WHEN** `mix precommit` runs
- **THEN** no test of the other package runs, and every diff-scoped step's table row names the one package

#### Scenario: a landed tree pushes on the fast path {#gates/FR-007/S2}
- **GIVEN** a fixture repository where `mix land` passed on tree T
- **WHEN** `mix prepush` runs on a head whose tree is T
- **THEN** it passes running no test, and its output names the recorded verdict of `land`

#### Scenario: nightly runs what land skips {#gates/FR-007/S3}
- **GIVEN** a gate configuration whose canary and mutation steps are assigned to `nightly` only
- **WHEN** `mix nightly` runs
- **THEN** its table lists every `land` step and the canary and mutation steps, and the ledger holds their rows under `nightly`

### Requirement: `gates/FR-008` - each rung has a measured time budget that only falls

Each run of a rung SHALL append a row with step `total` and the run's
wall seconds to the catch ledger. `ops/baselines/ladder.tsv` SHALL hold
one row per rung: the rung, its budget in wall seconds, its target, and
a comment `# MEASURED <YYYY-MM-DD> p90 of <n> runs`. A run whose wall
time exceeds its rung's budget SHALL print `over budget: <seconds> s
against <budget> s` and its three slowest steps, and SHALL NOT fail for
it (`testing/FR-059`). `mix gatehouse.ladder --write` SHALL set a row to
the p90 of its rung's last 20 passing `total` rows when that is lower
than the row, SHALL never raise a row, and SHALL rewrite the row's
`MEASURED` comment. A diff that raises a budget SHALL name its deciding
change as `verification/FR-1093` requires.

#### Scenario: a run records its wall time {#gates/FR-008/S1}
- **GIVEN** a fixture repository with an empty ledger
- **WHEN** `mix precommit` runs
- **THEN** the ledger's last row has gate `precommit`, step `total` and the run's wall seconds

#### Scenario: over budget warns {#gates/FR-008/S2}
- **GIVEN** a `precommit` budget of 1 s and steps that sleep 0.5 s, 0.8 s, 1.0 s and 0.1 s
- **WHEN** `mix precommit` runs
- **THEN** it exits 0, prints `over budget` with the run's seconds and 1 s, and names the three sleeping steps of 1.0, 0.8 and 0.5 s in that order

#### Scenario: the ratchet lowers {#gates/FR-008/S3}
- **GIVEN** a `prepush` row of 900 s and 20 passing `total` rows whose p90 is 610 s
- **WHEN** `mix gatehouse.ladder --write` runs
- **THEN** the row reads 610 with a `MEASURED` comment naming the run's date and 20 runs

#### Scenario: the ratchet never raises {#gates/FR-008/S4}
- **GIVEN** a `prepush` row of 500 s and 20 passing `total` rows whose p90 is 610 s
- **WHEN** `mix gatehouse.ladder --write` runs
- **THEN** the row still reads 500

### Requirement: `gates/FR-009` - a conformance check reports how a repository's ladder differs

`mix gatehouse.ladder --check` SHALL report, each finding naming the
file and the fix: a rung with no alias; an alias whose commands are not
exactly `gatehouse.run <rung>`; a `pre-commit` hook that does not run
`mix precommit`; a `pre-push` hook that does not run the rungs declared
with `push:` (`gates/FR-053`); a `precommit` or
`prepush` step that runs a whole test suite; a rung with no budget row
or a row with no `MEASURED` comment; a `nightly` rung with no
`ladder: [nightly: [schedule:]]`; and a lane-worker file that differs
from its sources (`coding-loop/FR-162`). It SHALL exit 1 on any finding.
The canary SHALL run it in each product and SHALL report the findings
without failing Lagrange's run.

#### Scenario: a conforming repository {#gates/FR-009/S1}
- **GIVEN** a fixture repository with the four aliases, Lagrange's two hooks, a measured row per rung and a nightly schedule
- **WHEN** `mix gatehouse.ladder --check` runs
- **THEN** it exits 0 and prints no finding

#### Scenario: a hand-listed product {#gates/FR-009/S2}
- **GIVEN** a fixture shaped like RESHER on 2026-11-06: hand-listed `precommit` and `prepush` aliases, a `prepush` holding `test`, no `land` or `nightly`, no `pre-push` hook
- **WHEN** `mix gatehouse.ladder --check` runs
- **THEN** it exits 1 naming both hand-listed aliases, the whole suite in `prepush`, the two missing rungs and the missing `pre-push` hook

#### Scenario: an unmeasured budget {#gates/FR-009/S3}
- **GIVEN** the repository of S1 with the `land` row's `MEASURED` comment removed
- **WHEN** `mix gatehouse.ladder --check` runs
- **THEN** it exits 1 naming `ops/baselines/ladder.tsv` and `land`

#### Scenario: the canary reports a product {#gates/FR-009/S4}
- **GIVEN** a canary over the product fixture of S2
- **WHEN** Lagrange's `nightly` runs the canary
- **THEN** the canary's step ends `warned` with the product's findings, and the run does not fail for them

### Requirement: `gates/FR-052` - a rung declares its properties and the engine reads them, never its name

Each rung SHALL be declared under `rungs:` in the gate configuration with
`scope:` (`:diff`, `:affected` or `:tree`), `seat:` (`:light` or
`:heavy`), `record:` (`:tree` or `:none`), `cheap_first:`,
`refresh_base:`, `offload:`, `push:` and `steps:` (the steps it runs
beside the ones assigned to it), and the preset SHALL declare the four
rungs of `gates/FR-014`. `Gatehouse.Gates` SHALL take every per-rung
behaviour from these properties and SHALL hold no branch on a rung's
name, so `mix <rung>` and `mix gatehouse.run <rung>` with any flags apply
the same properties. A step SHALL read the rung it runs in from the run
context, and no gate SHALL set an environment variable to tell its
steps the rung. An unknown property or value SHALL stop the run before
its first step, naming the rung, the key and the allowed values.

#### Scenario: a renamed rung keeps its behaviour {#gates/FR-052/S1}
- **GIVEN** a fixture declaring a rung `commit` with `scope: :diff, record: :tree, steps: [:dead_paths]` and no rung named `precommit`
- **WHEN** `mix gatehouse.run commit` runs on a staged edit
- **THEN** `dead_paths` runs, and the tree's pass is recorded under `commit`

#### Scenario: properties, not the name {#gates/FR-052/S2}
- **GIVEN** `prepush` declared with `cheap_first: false, refresh_base: false`
- **WHEN** `mix gatehouse.run prepush` runs
- **THEN** no cheap stage runs before the seat and the base ref is not fetched

#### Scenario: the rung from the run context {#gates/FR-052/S3}
- **GIVEN** a step that prints the rung it reads from the run context
- **WHEN** `mix prepush` runs
- **THEN** the step prints `prepush`, and the step's environment holds no `LAGRANGE_PREPUSH`

#### Scenario: an unknown value {#gates/FR-052/S4}
- **GIVEN** `rungs: [precommit: [scope: :all]]`
- **WHEN** `mix gatehouse.run precommit` runs
- **THEN** it exits 1 before any step, naming `rungs.precommit.scope` and `:diff`, `:affected`, `:tree`

### Requirement: `gates/FR-053` - the push hook runs the rungs declared for a push

A rung's `push:` SHALL be `:trunk`, `:branch` or absent, and at most one
rung SHALL hold each value. For a push to the trunk named by the
resolved `base:`, the push hook SHALL ask for the recorded pass of the
`push: :trunk` rung on each pushed head's tree and SHALL refuse the push
naming `mix <rung>` when none is recorded. For a push to any other
branch it SHALL run `mix gatehouse.run <rung>` of the `push: :branch`
rung on the pushed head, which takes a recorded pass of that tree
without running a step. The preset SHALL declare `prepush` as
`push: :trunk` and `precommit` as `push: :branch`, and the push values
of `gates/FR-047` SHALL be derived from these rungs, with `mix
gatehouse.ladder --check` failing a value set by hand that names no
declared rung.

#### Scenario: the trunk from the settings {#gates/FR-053/S1}
- **GIVEN** `base: "trunk"` and a recorded `prepush` pass on the head's tree
- **WHEN** the head is pushed to `refs/heads/trunk` and then to `refs/heads/main`
- **THEN** the first push passes running no step, and the second runs `mix gatehouse.run precommit` as a branch push

#### Scenario: an unrecorded trunk push {#gates/FR-053/S2}
- **GIVEN** no recorded `prepush` pass on the head's tree
- **WHEN** the head is pushed to the trunk
- **THEN** the push is refused, and the message names `mix prepush`

#### Scenario: a shadowing alias is never run {#gates/FR-053/S3}
- **GIVEN** a project alias `"openspec.check": ["cmd openspec validate --all --strict"]`
- **WHEN** a branch is pushed
- **THEN** the hook runs `mix gatehouse.run precommit`, and `openspec validate` does not run

#### Scenario: two trunk rungs {#gates/FR-053/S4}
- **GIVEN** `precommit` and `prepush` both declared `push: :trunk`
- **WHEN** `mix gatehouse.ladder --check` runs
- **THEN** it exits 1 naming `push: :trunk` and both rungs

### Requirement: `gates/FR-054` - the rung table is generated from the declarations

`mix gatehouse.table` SHALL render one row per declared rung, in ladder
order, with its trigger, scope, seat, step count and budget, from the
rung declarations alone. A committed doc SHALL hold no hand-written
table of rungs or tiers. `mix gatehouse.ladder --check` SHALL report a
doc under the configured docs directory that names a rung or tier no
rung declares, naming the file, the line and `mix gatehouse.table`.

#### Scenario: rendered from the declarations {#gates/FR-054/S1}
- **GIVEN** a fixture whose preset rungs are overridden with `land: [seat: :light]`
- **WHEN** `mix gatehouse.table` runs
- **THEN** the rung table lists four rows in ladder order, and the `land` row shows seat `light`

#### Scenario: a tier no rung declares {#gates/FR-054/S2}
- **GIVEN** a doc `docs/agents/gates.md` whose table names `T2` and `T3`
- **WHEN** `mix gatehouse.ladder --check` runs
- **THEN** it exits 1 naming the file, the line of each tier and `mix gatehouse.table`

#### Scenario: a doc naming declared rungs {#gates/FR-054/S3}
- **GIVEN** a doc that names `precommit` and `land` in prose
- **WHEN** `mix gatehouse.ladder --check` runs
- **THEN** it reports nothing for that doc

### Requirement: `gates/FR-055` - the preflight checks the Mix archives a gate needs

`preflight: [archives:]` SHALL name each Mix archive a gate needs with
its version requirement. The preflight SHALL report a missing archive,
or one outside its requirement, as a gap whose fix is the
`mix archive.install hex <name> <requirement> --force` command, before
the gate's first step. `mix gatehouse.ladder --check` SHALL report a CI
job script that installs an archive the preflight does not list.

#### Scenario: a missing archive {#gates/FR-055/S1}
- **GIVEN** `preflight: [archives: [phx_new: "~> 1.8"]]` and a Mix home with no `phx_new`
- **WHEN** `mix prepush` runs
- **THEN** it stops before its first step with a gap naming `phx_new` and `mix archive.install hex phx_new ~> 1.8 --force`

#### Scenario: an installed archive {#gates/FR-055/S2}
- **GIVEN** the same setting and `phx_new` 1.8.1 installed
- **WHEN** the preflight runs
- **THEN** it reports no archive gap

#### Scenario: CI installs outside the preflight {#gates/FR-055/S3}
- **GIVEN** a `.gitlab-ci.yml` whose job script runs `mix archive.install hex phx_new --force` and no `preflight: [archives:]`
- **WHEN** `mix gatehouse.ladder --check` runs
- **THEN** it exits 1 naming `.gitlab-ci.yml`, the line and `preflight: [archives:]`
