## ADDED Requirements

### Requirement: `coding-loop/FR-389` - the host prepush derives the gate records on the tree it proves

Before its first step, a host prepush SHALL rehearse in one turn every
change the `loop.rehearsal` step would reject on its worktree, the set of
`coding-loop/FR-266`: a missing record as well as one that names another
tree of the accounting files of `coding-loop/FR-246`, an archived change's record in its
archived directory, and SHALL drop every
baseline and ceiling row that no longer holds. It SHALL prove the tree
that results and record the pass with the patch that took SHA to that
tree. Importing the pass SHALL commit the patch alone on SHA, so the new
commit's tree is the proved tree. A patch that touches a path other than a
rehearsal record, a baseline or a ceiling SHALL be refused at import,
naming the path.

#### Scenario: a stale record is rehearsed and travels with the pass {#coding-loop/FR-389/S1}
- **GIVEN** a branch at SHA whose base landed a change to `runner.ex`, three open loop changes whose `rehearsal.txt` names the older lib tree, and a stub agent CLI that converges
- **WHEN** the host prepush runs for SHA and passes, and then `mix gatehouse.passed.import prepush SHA --patch` runs in the lane
- **THEN** one rehearsal turn ran, the three records name the proved lib tree, the lane holds one new commit touching only those three files with a `Records-For:` trailer naming SHA, and the imported pass is for that commit

#### Scenario: a stale baseline row is dropped before the steps {#coding-loop/FR-389/S2}
- **GIVEN** a base whose `surface.baseline` lists an export that another package now calls
- **WHEN** the host prepush runs
- **THEN** `package_surface` passes, the records patch drops that one row, and no other row changes

#### Scenario: a patch outside the records is refused {#coding-loop/FR-389/S3}
- **GIVEN** a records patch that also changes `packages/lagrange_loop/lib/lagrange/loop/runner.ex`
- **WHEN** the pass is imported
- **THEN** the import exits non-zero naming `runner.ex`, and nothing is committed or imported

#### Scenario: a missing record is derived too {#coding-loop/FR-389/S4}
- **GIVEN** a branch that changes `runner.ex` and names one change with no `rehearsal.txt`, one whose record names an older tree and one archived on the branch with no record
- **WHEN** the derive phase selects what to rehearse
- **THEN** it selects exactly those three, the set `loop.rehearsal` rejects, and the archived one's record is written in its archived directory

### Requirement: `coding-loop/FR-390` - the rehearsal step fails a lane only for its own changes

In every gate, the `loop.rehearsal` step SHALL fail only a change whose
directory the diff touches or that a `Change:` trailer of the range names,
and only when the diff changes the loop's accounting files. A missing or
stale record of any other open change SHALL be a base note naming the
change and `mix lagrange.loop rehearse --stale`, and SHALL NOT fail the
step.

#### Scenario: another change's stale record is a note {#coding-loop/FR-390/S1}
- **GIVEN** a branch of change `c` that changes `runner.ex` with a current record, and 12 other open changes whose records name the base's lib tree
- **WHEN** `mix prepush` runs without a derive phase
- **THEN** `loop.rehearsal` passes and prints one base note naming the 12 changes and `mix lagrange.loop rehearse --stale`

#### Scenario: the lane's own stale record still fails {#coding-loop/FR-390/S2}
- **GIVEN** the same branch with `c`'s record naming the base's lib tree
- **WHEN** `mix prepush` runs
- **THEN** `loop.rehearsal` fails naming `c` and `mix lagrange.loop rehearse c`, and not the 12 others

#### Scenario: a base with only stale records is not red {#coding-loop/FR-390/S3}
- **GIVEN** a base head whose only gate finding would be stale records of open changes
- **WHEN** the loop's start check runs the finish gate on the base head
- **THEN** the gate passes with a base note and the loop starts

## MODIFIED Requirements

### Requirement: `coding-loop/FR-246` - a change to the loop's accounting lands after one real attended turn

`mix lagrange.loop rehearse CHANGE` SHALL create a scratch repository with a
one-task fixture change, SHALL run `mix lagrange.loop run` on it attended with
the cheapest model of the loop's model table, and SHALL write
`openspec/changes/CHANGE/rehearsal.txt` with the agent CLI version, the model,
the tree hash of the accounting files it ran on (`runner.ex`, `prompt.ex`, `status.ex` and the files under `agent/` in `packages/lagrange_loop/lib/lagrange/loop/`), and the status lines
`mix lagrange.loop status` printed for the run. A `precommit` step SHALL fail
a diff that changes `runner.ex`, `prompt.ex`, `status.ex` or a file under
`agent/` in `packages/lagrange_loop/lib/lagrange/loop/` when the change named
by the branch carries no `rehearsal.txt` or one whose tree hash differs from
the hash of the same files in the tree being committed, and SHALL name `mix lagrange.loop rehearse CHANGE`
as the fix. The step SHALL read the `rehearsal.txt` of a change already
archived, `openspec/changes/archive/*-CHANGE/rehearsal.txt` (the newest
match), when the open directory has none. At `precommit` the step SHALL judge only the changes whose directory under `openspec/changes/` the diff touches or that a `Change:` trailer names; in `prepush` it SHALL judge every open change with a `rehearsal.txt`. `mix lagrange.land` SHALL judge every open change too, and when it finds stale rehearsals it SHALL run `mix lagrange.loop rehearse CHANGE` for each as the orchestrator actor on the land tree and commit the new `rehearsal.txt` files there, instead of failing.
A record that holds a whole-lib tree hash SHALL be read as stale once, so the next rehearsal turn rewrites every open record under the key of the accounting files.
The step SHALL NOT name a change whose `.openspec.yaml` reads `status: draft`
because the diff touches its directory, in `prepush`, at `precommit` and in
the landing's set; a change a `Change:` trailer of the range names is still
named, draft or not.
A lane hand-back for such a change
SHALL quote the status lines.

#### Scenario: an accounting diff without a rehearsal fails the step {#coding-loop/FR-246/S1}
- **GIVEN** a branch of change `c` whose diff changes `packages/lagrange_loop/lib/lagrange/loop/runner.ex`, and no `openspec/changes/c/rehearsal.txt`
- **WHEN** `precommit` runs
- **THEN** the `loop.rehearsal` step fails naming `mix lagrange.loop rehearse c`

#### Scenario: a rehearsal of another tree fails, one of this tree passes, other diffs need none {#coding-loop/FR-246/S2}
- **GIVEN** the same branch with a `rehearsal.txt` whose tree hash is that of the base, then one whose tree hash is that of the committed accounting files, then a branch whose diff changes only `packages/lagrange_loop/test/`
- **WHEN** `precommit` runs on each
- **THEN** the first fails naming `mix lagrange.loop rehearse c`, the second passes, and the third passes with no `rehearsal.txt`

#### Scenario: a rehearsal runs one real turn and records its status lines {#coding-loop/FR-246/S3}
- **GIVEN** a signed-in agent CLI, in the `integration_cli` tier
- **WHEN** a person runs `mix lagrange.loop rehearse c`
- **THEN** the scratch loop converges its one task, and `openspec/changes/c/rehearsal.txt` holds the CLI version, the cheapest model, the tree hash of the accounting files and a `status` session line with `peak` and `budget`

#### Scenario: an archived change's rehearsal is read {#coding-loop/FR-246/S4}
- **GIVEN** a branch whose diff changes `runner.ex`, a commit naming change `c`, and `c` archived under `openspec/changes/archive/` with a `rehearsal.txt`
- **WHEN** `precommit` runs with that file's tree hash first that of the committed accounting files, then another tree
- **THEN** the first passes and the second fails naming `mix lagrange.loop rehearse c`

#### Scenario: precommit leaves untouched changes alone {#coding-loop/FR-246/S5}
- **GIVEN** a diff that changes `runner.ex` and `openspec/changes/c/`, and open changes `x` and `y` whose `rehearsal.txt` records an older tree
- **WHEN** `precommit` runs
- **THEN** the `loop.rehearsal` step judges `c` alone and does not name `x` or `y`

#### Scenario: prepush judges the whole set {#coding-loop/FR-246/S6}
- **GIVEN** the same tree
- **WHEN** `prepush` runs
- **THEN** the step fails naming `x` and `y` with `mix lagrange.loop rehearse` as the fix

#### Scenario: land rehearses what is stale {#coding-loop/FR-246/S7}
- **GIVEN** a land tree where open changes `x` and `y` hold a stale `rehearsal.txt`
- **WHEN** `mix lagrange.land` reaches its gates
- **THEN** it rehearses `x` and `y` as the orchestrator actor on that tree, commits both `rehearsal.txt` files there, and goes on to the gates

#### Scenario: a draft change is not rehearsed, an approved one is {#coding-loop/FR-246/S8}
- **GIVEN** a diff that changes `runner.ex` and touches `openspec/changes/d/` with `status: draft` and `openspec/changes/a/` with `status: approved`, and no `rehearsal.txt` for either
- **WHEN** the step judges the range in `prepush` and `pending/2` lists the changes to rehearse
- **THEN** both name `a` and neither names `d`, and a commit with a `Change: d` trailer makes both name `d` too

#### Scenario: a lib change outside the accounting files {#coding-loop/FR-246/S9}
- **GIVEN** an open change with a current record and a diff that changes only `packages/lagrange_loop/lib/lagrange/loop/land.ex`
- **WHEN** `prepush` runs
- **THEN** `loop.rehearsal` passes and the record is not stale; when the diff changes `runner.ex` instead, the record is stale

### Requirement: `coding-loop/FR-351` - one rehearsal turn serves every change on one lib tree

`mix lagrange.loop rehearse` SHALL accept several changes, and `--stale`
for the set the product's `loop.rehearsal` step would reject, configured
as `config :lagrange_loop, rehearsal_pending:`, else every open change
whose `rehearsal.txt` records another tree of the accounting files of
`coding-loop/FR-246`,
and SHALL run one rehearsal turn for
all of them. When the turn converges it SHALL write the same record
(`coding-loop/FR-246`) into the `rehearsal.txt` of each named change;
when it does not, it SHALL write none and SHALL exit non-zero naming each
change. `mix lagrange.land` SHALL rehearse its pending changes through
one such run and SHALL commit their records in one commit.

#### Scenario: three stale changes, one turn {#coding-loop/FR-351/S1}
- **GIVEN** a checkout with three open changes whose `rehearsal.txt` names an older lib tree and a fake agent that converges
- **WHEN** `mix lagrange.loop rehearse --stale` runs
- **THEN** the agent is started once and all three records name the current lib tree with outcome `converged`

#### Scenario: a turn that does not converge {#coding-loop/FR-351/S2}
- **GIVEN** the checkout of S1 and a fake agent whose turn fails
- **WHEN** `mix lagrange.loop rehearse --stale` runs
- **THEN** it exits non-zero naming the three changes and no `rehearsal.txt` changes

#### Scenario: the land commits once {#coding-loop/FR-351/S3}
- **GIVEN** a land tree with two pending rehearsals and a fake agent that converges
- **WHEN** the land's rehearsal phase runs
- **THEN** the agent is started once and one commit holds both records
