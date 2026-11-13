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
