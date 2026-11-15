## MODIFIED Requirements

### Requirement: `coding-loop/FR-246` - a change to the loop's accounting lands after one real attended turn

`mix lagrange.loop rehearse CHANGE` SHALL create a scratch repository with a
one-task fixture change, SHALL run `mix lagrange.loop run` on it attended with
the cheapest model of the loop's model table, and SHALL write
`openspec/changes/CHANGE/rehearsal.txt` with the agent CLI version, the model,
the tree hash of `packages/lagrange_loop/lib` it ran on, and the status lines
`mix lagrange.loop status` printed for the run. A `precommit` step SHALL fail
a diff that changes `runner.ex`, `prompt.ex`, `status.ex` or a file under
`agent/` in `packages/lagrange_loop/lib/lagrange/loop/` when the change named
by the branch carries no `rehearsal.txt` or one whose tree hash differs from
the tree being committed, and SHALL name `mix lagrange.loop rehearse CHANGE`
as the fix. The step SHALL read the `rehearsal.txt` of a change already
archived, `openspec/changes/archive/*-CHANGE/rehearsal.txt` (the newest
match), when the open directory has none. At `precommit` the step SHALL judge only the changes whose directory under `openspec/changes/` the diff touches or that a `Change:` trailer names; in `prepush` it SHALL judge every open change with a `rehearsal.txt`. `mix lagrange.land` SHALL judge every open change too, and when it finds stale rehearsals it SHALL run `mix lagrange.loop rehearse CHANGE` for each as the orchestrator actor on the land tree and commit the new `rehearsal.txt` files there, instead of failing.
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
- **GIVEN** the same branch with a `rehearsal.txt` whose tree hash is that of the base, then one whose tree hash is that of the committed `packages/lagrange_loop/lib`, then a branch whose diff changes only `packages/lagrange_loop/test/`
- **WHEN** `precommit` runs on each
- **THEN** the first fails naming `mix lagrange.loop rehearse c`, the second passes, and the third passes with no `rehearsal.txt`

#### Scenario: a rehearsal runs one real turn and records its status lines {#coding-loop/FR-246/S3}
- **GIVEN** a signed-in agent CLI, in the `integration_cli` tier
- **WHEN** a person runs `mix lagrange.loop rehearse c`
- **THEN** the scratch loop converges its one task, and `openspec/changes/c/rehearsal.txt` holds the CLI version, the cheapest model, the tree hash of `packages/lagrange_loop/lib` and a `status` session line with `peak` and `budget`

#### Scenario: an archived change's rehearsal is read {#coding-loop/FR-246/S4}
- **GIVEN** a branch whose diff changes `runner.ex`, a commit naming change `c`, and `c` archived under `openspec/changes/archive/` with a `rehearsal.txt`
- **WHEN** `precommit` runs with that file's tree hash first that of the committed `packages/lagrange_loop/lib`, then another tree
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
