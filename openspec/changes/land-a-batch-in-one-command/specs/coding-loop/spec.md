## ADDED Requirements

### Requirement: `coding-loop/FR-357` - a landing forecasts conflicts and packs batches

Before it merges anything, the landing SHALL test each lane against the
mirror's main and each pair of lanes with a merge that writes no ref, and
SHALL put two lanes in different batches when they conflict, or change a
common path that has no merge driver. A lane that conflicts with the
mirror's main SHALL leave every batch and return to its lane with the
paths. `--plan` SHALL print the batches, each lane's changed paths and each
conflict, and change nothing.

#### Scenario: two lanes on one prose file {#coding-loop/FR-357/S1}
- **GIVEN** lanes A and B that both edit `docs/agents/gates.md`, and lane C that edits other paths
- **WHEN** `mix lagrange.land A B C --plan` runs
- **THEN** it prints two batches, A with C and B alone, names `docs/agents/gates.md`, and no ref moved

#### Scenario: overlap only on driver paths {#coding-loop/FR-357/S2}
- **GIVEN** lanes A and B whose only common path is `docs/agents/measurements.md`, declared `merge=union`
- **WHEN** the plan is made
- **THEN** A and B share one batch

#### Scenario: a lane that conflicts with main {#coding-loop/FR-357/S3}
- **GIVEN** lane D that conflicts with the mirror's main in `config.ex`
- **WHEN** the plan is made
- **THEN** D is in no batch and the output names D, `config.ex` and the command that merges main into D

### Requirement: `coding-loop/FR-358` - hot bookkeeping files merge by driver

The repository SHALL declare a merge driver for each append-only ledger, for
`tasks.md`, and for each generated file with a writer, and `mix setup` SHALL
register them. The `tasks` driver SHALL resolve a conflict on a line that
differs between the sides only in its checkbox by keeping the ticked side,
and SHALL leave every other conflict. The `regenerate` driver SHALL run the
file's writer on the merged tree and fail when the writer fails.

#### Scenario: a tick on both sides {#coding-loop/FR-358/S1}
- **GIVEN** two branches, one ticking task 1.1 and one ticking task 1.2 of the same `tasks.md`, with the other's line unchanged
- **WHEN** they merge
- **THEN** both tasks are ticked and no conflict remains

#### Scenario: a reworded task conflicts {#coding-loop/FR-358/S2}
- **GIVEN** two branches that reword the text of task 1.1 differently
- **WHEN** they merge
- **THEN** the conflict on task 1.1 remains

#### Scenario: a generated snapshot {#coding-loop/FR-358/S3}
- **GIVEN** two branches that each add a public function and so change `api.snapshot`
- **WHEN** they merge
- **THEN** `api.snapshot` equals what its writer produces on the merged tree

### Requirement: `coding-loop/FR-359` - one command lands a batch to the push

`mix lagrange.land BRANCH... --batch NAME` SHALL, in this order: plan the
batches, merge each batch in a throwaway detached worktree on the mirror's
main, rehearse every pending change of the batch in one turn, queue the
batch's prepush through the heavy-run queue and wait on it by id, and on a
green verdict import the pass for the batch head. With `--push` it SHALL
then move `main` and `green` to the head only if both still hold the values
it read, and otherwise merge the moved main and run again once. A red batch
of more than one lane SHALL be bisected as `testing/FR-1221` says. The
command SHALL make no commit on, and leave no change in, the caller's
checkout.

#### Scenario: a green batch lands {#coding-loop/FR-359/S1}
- **GIVEN** lanes A and C that the plan puts in one batch, a pending rehearsal in A, and a green queued prepush
- **WHEN** `mix lagrange.land A C --batch b1 --push` runs
- **THEN** the rehearsal ran in one turn, the pass is recorded for the batch head, `main` and `green` hold it, and the caller's checkout is unchanged

#### Scenario: main moved during the prepush {#coding-loop/FR-359/S2}
- **GIVEN** a green batch whose push finds `main` moved by another landing
- **WHEN** the compare-and-swap fails
- **THEN** the command merges the new main, runs the prepush once more and pushes only on green, and a second move stops it naming both heads

#### Scenario: a red batch bisects {#coding-loop/FR-359/S3}
- **GIVEN** a batch of four lanes whose third fails the prepush
- **WHEN** the command runs with `--push`
- **THEN** the other three land and the third is named with its failed steps, as `testing/FR-1221` says

#### Scenario: no push without the flag {#coding-loop/FR-359/S4}
- **GIVEN** a green batch
- **WHEN** the command runs without `--push`
- **THEN** it prints the one push command and no remote ref moved

### Requirement: `coding-loop/FR-440` - a landing checks the product's derived files before it takes a prepush seat

`mix lagrange.land` SHALL, after the merge and before it enqueues the prepush, run each check the product declares in `derived:` of its `.gatehouse.exs` (a name, a check command, a fix command, a kind of `:regenerable` or `:reviewed`, and a cap in seconds), in the merged worktree. A check that fails SHALL stop the landing before any seat is taken, naming the check and its fix command. For a `:regenerable` check the command SHALL first run the fix, commit its output in a commit of its own on the batch branch, and run the check again; it stops only if the check still fails. For a `:reviewed` check, such as pending code generation that writes a migration, the command SHALL never run the fix or commit anything, and SHALL report the fix command and the lane that needs it. A check that does not finish within its cap SHALL be reported `unchecked` and SHALL NOT stop the landing. A product that declares no `derived:` runs nothing.

#### Scenario: a stale derived section is regenerated {#coding-loop/FR-440/S1}
- **GIVEN** a batch whose merged tree has a stale `:regenerable` derived section, and a green prepush
- **WHEN** `mix lagrange.land` runs
- **THEN** the batch branch gains one commit holding only the regenerated file, the check passes on the second run, and the prepush is enqueued after that commit

#### Scenario: pending code generation stops the landing in seconds {#coding-loop/FR-440/S2}
- **GIVEN** a `:reviewed` check that fails because a resource gained timestamps and no migration exists
- **WHEN** `mix lagrange.land` runs
- **THEN** it exits non-zero within the check's cap naming the check, its fix command and the lane, it commits nothing, and no prepush is enqueued

#### Scenario: a check past its cap does not block {#coding-loop/FR-440/S3}
- **GIVEN** a declared check that runs longer than its cap
- **WHEN** `mix lagrange.land` runs
- **THEN** the report lists the check as `unchecked` and the prepush is enqueued

#### Scenario: no declaration, no checks {#coding-loop/FR-440/S4}
- **GIVEN** a product whose `.gatehouse.exs` has no `derived:`
- **WHEN** `mix lagrange.land` runs
- **THEN** no derived check starts and the landing proceeds as before
