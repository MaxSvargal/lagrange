## ADDED Requirements

### Requirement: `verification/FR-9125` - `mix openspec.check` checks a named change ready and fixes what is mechanical

`Gatehouse.OpenSpec.Ready.check/2` SHALL return, for each named change, one finding per fault with its change, file,
task or id, level and fix (`verification/FR-045`): `openspec validate CHANGE --strict`; a requirement id of the
change that another change or a spec holds, or that is not reserved; each card fault `Card.lint/2` returns
(`spec-process/FR-003`: `writes`, `reads`, `after`, `proves`); a Verify that names a Mix task the tree does not
define and an open task without `{tokens: N}` (`verification/FR-1178`); and an unbacked `depends_on` edge
(`verification/FR-1294`). Each of these SHALL be an `error`; a wait on another change and an unmet `depends_on` SHALL
be a `note`. `mix openspec.check` SHALL run it as one step of `Ops.Gates.steps(:openspec_check)`
(`verification/FR-068`). With changes named, `mix openspec.check CHANGE...` SHALL run that step on them only, SHALL
exit non-zero only for an `error` of a named change, and SHALL print each other step's failure under `base:` without
counting it; its content key SHALL hold the names. With no change named, the step SHALL read every `draft` and report
its errors as a warning. `mix openspec.check --fix CHANGE...` SHALL first run, once, the command fix of each finding
of a named change: `mix gatehouse.openspec.renumber CHANGE` for a colliding id (`verification/FR-1382`), `mix
gatehouse.openspec.id_next --claim ID` for an unreserved id (`verification/FR-1158`), and the edge drop of `mix
gatehouse.openspec.status --fix` on the named change's metadata only; it SHALL print each fix, write no file of
another change, then run the checks. No other Mix task or alias SHALL run these rules.

#### Scenario: a ready change passes {#verification/FR-9125/S1}
- **GIVEN** a draft that validates, holds reserved ids, cites the change it depends on, and has one task with a complete card, an estimate and a Verify naming `mix test`
- **WHEN** `mix openspec.check` runs with the draft named
- **THEN** it prints no `error` for the draft and exits 0

#### Scenario: a bad card and an undefined Mix task fail {#verification/FR-9125/S2}
- **GIVEN** the draft of S1 with its task missing `{reads:}` and its Verify naming `mix no.such`
- **WHEN** `mix openspec.check` runs with the draft named
- **THEN** it prints two `error` lines naming the task, one `reads` and one `no.such`, each with its fix, and exits non-zero

#### Scenario: another change's fault does not count {#verification/FR-9125/S3}
- **GIVEN** the draft of S1 and another open change whose delta does not validate
- **WHEN** `mix openspec.check` runs with the draft named
- **THEN** the other change's fault is printed under `base:` and the run exits 0

#### Scenario: a whole-tree run warns on a draft {#verification/FR-9125/S4}
- **GIVEN** the tree of S3 with the other change fixed, and the draft of S2
- **WHEN** `mix openspec.check` runs with no change named
- **THEN** the `change ready` step reports the draft's two findings as a warning and the run exits 0

#### Scenario: fix re-takes a colliding id and drops an unbacked edge {#verification/FR-9125/S5}
- **GIVEN** the draft of S1 whose requirement id another change holds and whose `depends_on` names a change it does not cite, and a second draft with an unbacked edge
- **WHEN** `mix openspec.check --fix` runs with the first draft named
- **THEN** the first draft's requirement and scenario ids carry the id `id_next` reserved, its edge is gone, both fixes are printed, the second draft is unchanged, and the run exits 0

#### Scenario: the rule module sets each level {#verification/FR-9125/S6}
- **GIVEN** a draft with a task without `{tokens: N}`, a task whose text waits for an open change, and an unbacked `depends_on` edge
- **WHEN** `Gatehouse.OpenSpec.Ready.check/2` reads it
- **THEN** the missing estimate and the unbacked edge are `error` findings naming their fixes, and the wait is a `note`

### Requirement: `verification/FR-9126` - approval refuses a change that is not ready, by the rules of `mix openspec.check`

`mix gatehouse.openspec.approve`, with or without `--check` and `--by`, SHALL call `Gatehouse.OpenSpec.Ready.check/2`
of `verification/FR-9125` on each named change, SHALL refuse a change with an `error` with `approve.not_ready`, each
error line and the command `mix openspec.check --fix CHANGE`, and SHALL approve the other named changes as before. A
`note` SHALL be printed and SHALL NOT refuse. No flag SHALL approve a change with an `error`.

#### Scenario: a not-ready change is refused and another approved {#verification/FR-9126/S1}
- **GIVEN** the drafts of `verification/FR-9125/S1` and `verification/FR-9125/S2`
- **WHEN** a person runs `mix gatehouse.openspec.approve` on both
- **THEN** the first is approved, the second keeps `status: draft`, and the output names `approve.not_ready`, its two errors and `mix openspec.check --fix` with its name

#### Scenario: a wait does not refuse {#verification/FR-9126/S2}
- **GIVEN** the draft of `verification/FR-9125/S1` with a task that waits for an open approved change
- **WHEN** `mix gatehouse.openspec.approve --check` runs on it
- **THEN** it would be approved and the wait is printed as a note

#### Scenario: approval and the check name the same findings {#verification/FR-9126/S3}
- **GIVEN** the draft of `verification/FR-9125/S2`
- **WHEN** `mix gatehouse.openspec.approve --check` and `mix openspec.check` run with it named
- **THEN** both name the same two errors

## MODIFIED Requirements

### Requirement: `verification/FR-1178` - an approved change is checked against its base before its first turn

A readiness check SHALL read each open numbered task of a change against
a tree without compiling it or using the network, and SHALL report: a
`mix` task named in the task's Verify text that the tree does not define
(`error`); a task text that waits for a change to land that is open with
an open task, or a `depends_on` dependency that is not met
(`verification/FR-1293`) (`error`); and a task without a `{tokens: N}`
estimate (`warning`). A Mix task SHALL count as defined when the tree
defines it, when it is a built-in or alias, or when a task of the same
change outside a Verify text names it. `mix gatehouse.openspec.approve`
SHALL refuse a change with an undefined Mix task or a missing estimate
with `approve.not_ready` (`verification/FR-9126`) and SHALL print a wait
without refusing. The loop SHALL start no model turn
for a task with an `error` finding of the first two kinds, SHALL record a
`skipped` event with the reason, and SHALL go on to the next task.

#### Scenario: a Mix task the tree does not define {#verification/FR-1178/S1}
- **GIVEN** a task whose Verify names `mix gatehouse.flake --load 2` and a tree with no such task
- **WHEN** the check reads the change
- **THEN** it reports an `error` finding for the task naming `gatehouse.flake`

#### Scenario: a defined, built-in, alias or self-created task {#verification/FR-1178/S2}
- **GIVEN** Verify steps naming a task the tree defines, `mix test`, an alias of a `mix.exs`, and a task that an earlier task of the same change adds
- **WHEN** the check reads the change
- **THEN** it reports no finding for any of them

#### Scenario: a task that waits for an open change {#verification/FR-1178/S3}
- **GIVEN** task 1.1 "After `x` lands, ...", `openspec/changes/x` present with an open task, and a change that depends on the open change `y`, which has an open task and none of whose requirement ids or modules the change names
- **WHEN** the check reads the change
- **THEN** it reports an `error` finding for 1.1 naming `x` and one for the dependency `y`; once every task of `x` is ticked the 1.1 finding is gone

#### Scenario: a missing estimate is a warning {#verification/FR-1178/S4}
- **GIVEN** a task with no `{tokens: N}`
- **WHEN** the check reads the change
- **THEN** it reports a `warning` finding for the task and no `error`

#### Scenario: approval prints the findings and still approves {#verification/FR-1178/S5}
- **GIVEN** a ready draft with one task whose text waits for an open change `x`, and a second draft with one task naming an undefined Mix task
- **WHEN** `mix gatehouse.openspec.approve` runs on both
- **THEN** the first is approved and the output names its task and `x`; the second keeps `status: draft` and the output names `approve.not_ready`, its task and the Mix task

#### Scenario: the loop parks the task before a turn {#verification/FR-1178/S6}
- **GIVEN** tasks 1.1 naming an undefined Mix task in its Verify and 1.2 plain
- **WHEN** the loop runs the change
- **THEN** only 1.2 gets a run, a `skipped` event names 1.1 with the Mix task, and the loop ends `waiting`

### Requirement: `verification/FR-1294` - each dependency edge is backed by what the change cites

The status check SHALL warn for each `depends_on` edge from a change C to an open change D when C cites no anchor of D (`verification/FR-1293`) and C's `proposal.md` does not name D, naming C, D and the anchors D has. `mix gatehouse.openspec.status --fix` SHALL drop each such edge from C's `depends_on` and leave every other line of C's metadata as it was. An edge to an archived change and a backed edge SHALL NOT be dropped. `mix gatehouse.openspec.approve` SHALL refuse a change with an unbacked edge with `approve.not_ready` (`verification/FR-9126`), naming the edge and `mix openspec.check --fix` with the change's name.

#### Scenario: an unbacked edge {#verification/FR-1294/S1}
- **GIVEN** approved B depending on open A, where B names no requirement id or module of A and B's proposal does not name A
- **WHEN** the status check runs, then `mix gatehouse.openspec.status --fix`
- **THEN** the check warns naming B and A and exits 0, and after `--fix` B's `depends_on` no longer holds A and B's other metadata lines are unchanged

#### Scenario: an edge the proposal names {#verification/FR-1294/S2}
- **GIVEN** the tree of S1, with B's proposal saying that B comes after A
- **WHEN** the status check runs with `--fix`
- **THEN** it reports nothing for the edge and B's `depends_on` still holds A

#### Scenario: an inferred edge stays {#verification/FR-1294/S3}
- **GIVEN** open A whose contract lists `App.Ledger`, the tree not defining `App.Ledger`, and B whose tasks name `App.Ledger` and whose `depends_on` is empty
- **WHEN** the status check runs with `--fix` twice
- **THEN** after the first run B depends on A, and the second run changes nothing and reports nothing for the edge

#### Scenario: approval prints the edge and approves {#verification/FR-1294/S4}
- **GIVEN** a draft B that is ready but for an unbacked edge to A
- **WHEN** `mix gatehouse.openspec.approve` runs on B, then `mix openspec.check --fix B`, then the approval again
- **THEN** the first approval keeps B a draft and prints `approve.not_ready`, B, A, that B cites nothing of A, and `mix openspec.check --fix B`; the second approves B
