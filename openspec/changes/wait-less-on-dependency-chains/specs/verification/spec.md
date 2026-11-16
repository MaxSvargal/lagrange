## ADDED Requirements

### Requirement: `verification/FR-1293` - a dependency is met once what the dependent cites from it has landed

A dependency D in the `depends_on` of a change C SHALL be met when D is archived, when every task of D is ticked on the tree, or when C cites at least one anchor of D and every anchor of D that C cites has landed. An anchor of D SHALL be a requirement id that D's delta adds or modifies, or a module that D's contract lists under `resources:`, and C SHALL cite it when C's proposal, design, tasks or delta names it. A cited requirement id SHALL have landed when at least one task of D names it and every task of D that names it is ticked on the tree; a cited module, when the tree defines it. The roadmap, the readiness check and the watch's start rule SHALL treat a met dependency as they treat an archived one. An archive step SHALL archive C only after each dependency is archived whose requirement C's delta modifies.

#### Scenario: a dependency with every task ticked {#verification/FR-1293/S1}
- **GIVEN** approved A with every task ticked and not archived, and approved B depending on A
- **WHEN** the roadmap is built
- **THEN** B is in wave 0 and startable, and the readiness check reports no dependency finding for B

#### Scenario: a cited requirement whose tasks are ticked {#verification/FR-1293/S2}
- **GIVEN** open A whose delta adds requirements R1 and R2, A's ticked task 1.1 naming R1 and open task 2.1 naming R2, approved B whose tasks name R1 only, and approved C whose design names R2, both depending on A
- **WHEN** the roadmap is built
- **THEN** B is startable, and C waits on A with the reason naming R2 and task 2.1

#### Scenario: a cited module the tree defines {#verification/FR-1293/S3}
- **GIVEN** open A with an open task whose contract lists `App.Ledger`, a tree that defines `App.Ledger`, and approved B depending on A whose tasks name `App.Ledger`
- **WHEN** the roadmap is built
- **THEN** B is startable

#### Scenario: nothing cited waits for the whole dependency {#verification/FR-1293/S4}
- **GIVEN** open A with one ticked and one open task, and approved B depending on A that names none of A's requirement ids or modules
- **WHEN** the roadmap is built and the readiness check reads B
- **THEN** B waits on A, and the check reports "depends on A, which has not landed"

#### Scenario: archive order is kept {#verification/FR-1293/S5}
- **GIVEN** A with every task ticked whose archive is refused, and B with every task ticked whose delta modifies a requirement A adds, both on the tree and neither archived
- **WHEN** `mix gatehouse.openspec.archive_ready` runs
- **THEN** neither A nor B is archived, and B's reason names A

### Requirement: `verification/FR-1294` - each dependency edge is backed by what the change cites

The status check SHALL warn for each `depends_on` edge from a change C to an open change D when C cites no anchor of D (`verification/FR-1293`) and C's `proposal.md` does not name D, naming C, D and the anchors D has. `mix gatehouse.openspec.status --fix` SHALL drop each such edge from C's `depends_on` and leave every other line of C's metadata as it was. An edge to an archived change and a backed edge SHALL NOT be dropped. `mix gatehouse.openspec.approve` SHALL print the unbacked edges of each change it approves and SHALL NOT refuse the approval for one.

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
- **GIVEN** a draft B that validates, with an unbacked edge to A
- **WHEN** `mix gatehouse.openspec.approve` runs on B
- **THEN** B is approved, and the output holds a line naming B, A and that B cites nothing of A

### Requirement: `verification/FR-1295` - the dependency chains are measured and their ceilings only fall

`mix gatehouse.openspec.roadmap --chains` SHALL print, from the tree: the open changes by status; the changes waiting on an unmet dependency and their share of the open changes; the count of changes at each depth, a change with no unmet dependency being at depth 1; the longest chain with its first and last change; the changes with every task ticked that are not archived; and the five changes with the most changes waiting on them transitively, each with its direct dependents and its ticked and total tasks. `--rule archived` SHALL print the same figures reading a dependency as met only when it is archived, `--json` SHALL print them as JSON, and neither SHALL write a file. `ops/baselines/blocked_share.ceiling` and `ops/baselines/longest_chain.ceiling` SHALL be scalar ceilings that `--chains --write` only lowers. The process check SHALL report a diff that takes a figure above its ceiling, naming the edges the diff adds, as a warning for a person and as an error under `GATEHOUSE_ACTOR=agent`.

#### Scenario: the figures of a tree {#verification/FR-1295/S1}
- **GIVEN** archived A; approved B with an open task depending on A; approved C depending on B; approved D with every task ticked; approved E depending on D
- **WHEN** `mix gatehouse.openspec.roadmap --chains --json` runs
- **THEN** it prints 4 open changes, all approved; 1 waiting (25%); depth 1: 3 and depth 2: 1; the longest chain of 2 from C to B; 1 change with every task ticked not archived (D); B first among the changes others wait on, with 1 direct dependent and 0 of 1 tasks ticked; and no file changed

#### Scenario: today's rule reproduced {#verification/FR-1295/S2}
- **GIVEN** the tree of S1
- **WHEN** the task runs with `--chains --rule archived`
- **THEN** it prints 2 waiting (50%), C and E, and the longest chain of 2

#### Scenario: a raise in a diff {#verification/FR-1295/S3}
- **GIVEN** `longest_chain.ceiling` at 2 on the base, and a diff that adds C to the `depends_on` of approved F so the longest chain is 3
- **WHEN** the process check runs, once with `GATEHOUSE_ACTOR=agent` and once without
- **THEN** both runs name F, C, the figure 3 and the ceiling 2; the agent's run fails and the person's run warns and exits 0

#### Scenario: a ceiling only falls {#verification/FR-1295/S4}
- **GIVEN** `longest_chain.ceiling` at 3
- **WHEN** `--chains --write` runs on a tree whose longest chain is 2, and later on one whose longest chain is 4
- **THEN** the ceiling reads 2 after the first run and still 2 after the second

## MODIFIED Requirements

### Requirement: `verification/FR-1011` — the roadmap is derived from change metadata

A draft SHALL be planned when it holds `design.md`, `tasks.md` and a
contract (or the proposed contract `verification/FR-1024` names), or when
its metadata sets `skip_specs: true` and it holds `tasks.md`, and its
metadata does not read `plan: ready`. A maintenance draft SHALL be a
planned draft with `skip_specs: true`, `origin: agent` and
`blast_radius: contained` that holds a proposal and tasks and no `specs/`
folder or contract.

`mix gatehouse.openspec.roadmap` SHALL print, from the metadata of every
change on the tree read through the product's dialect: waves, where wave 0
holds open changes whose dependencies are all met (`verification/FR-1293`)
and wave n holds open changes whose latest unmet dependency is in wave
n-1; each change's state (draft to plan; planned draft waiting for
approval; approved and startable; approved and waiting, naming each unmet
dependency; archived); its radius, `stream:`, `exclusive:`, `milestone:`
and `origin:`. For each milestone in `openspec: [milestones:]` (a name and
what a person sees when it is reached), it SHALL print the open changes it
waits on: those marked with it and every open change they depend on.
`--json` SHALL print the same as JSON, and `--markdown` as a table. The
task SHALL write no file.

#### Scenario: three changes in order {#verification/FR-1011/S1}
- **GIVEN** archived A, approved B depending on A, and draft C depending on B
- **WHEN** the task runs
- **THEN** B is in wave 0 and startable, C is in wave 1 and a draft, A is archived, and no file changed

#### Scenario: a block list of dependencies {#verification/FR-1011/S2}
- **GIVEN** a change whose `depends_on:` is a block list over two lines
- **WHEN** the task runs with `--json`
- **THEN** the output names both dependencies and the same waves as with the same list written on one line

#### Scenario: a milestone {#verification/FR-1011/S3}
- **GIVEN** `milestones: [m1: "a company with its warehouses"]`, open change B marked `milestone: m1`, and open change A that B depends on
- **WHEN** the task runs
- **THEN** m1 is printed with its text, waiting on A and B; once both are archived it is printed as reached

#### Scenario: a maintenance draft {#verification/FR-1011/S4}
- **GIVEN** a draft with `skip_specs: true`, `origin: agent`, a proposal and tasks
- **WHEN** the task runs
- **THEN** the draft is planned and waiting for approval, marked as maintenance

#### Scenario: a met dependency that is not archived {#verification/FR-1011/S5}
- **GIVEN** approved A with every task ticked and not archived, approved B with an open task depending on A, and draft C depending on B
- **WHEN** the task runs
- **THEN** A and B are in wave 0, B is startable, and C is in wave 1 and a draft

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
SHALL print the findings of each change it approves or would approve and
SHALL NOT refuse an approval for one. The loop SHALL start no model turn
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
- **GIVEN** a draft that validates, with one task naming an undefined Mix task
- **WHEN** `mix gatehouse.openspec.approve` runs on it
- **THEN** the change is approved and the output holds a line naming the task and the Mix task

#### Scenario: the loop parks the task before a turn {#verification/FR-1178/S6}
- **GIVEN** tasks 1.1 naming an undefined Mix task in its Verify and 1.2 plain
- **WHEN** the loop runs the change
- **THEN** only 1.2 gets a run, a `skipped` event names 1.1 with the Mix task, and the loop ends `waiting`
