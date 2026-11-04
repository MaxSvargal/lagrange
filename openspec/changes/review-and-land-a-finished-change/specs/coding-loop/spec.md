## ADDED Requirements

### Requirement: `coding-loop/FR-019` — a reviewing agent judges the whole change before it is finished

When every task of a change has converged, the loop SHALL start a
reviewer: a fresh agent session, not the coder's, whose tools cannot
change the worktree, and whose prompt holds the change's proposal and
tasks, the specifications and contract it has, and the diff against the
base, and not the coder's sessions. The reviewer SHALL answer with findings shaped as the
gate's (file, line, message, fix) and a verdict. Blocking findings SHALL
go to a repair run with a fresh coder session that holds them, graded by
the gate as any task, and the reviewer SHALL judge again. Past
`review_rounds` (default 2) the change SHALL park with an ask naming the
open findings. For a change whose `blast_radius` is `critical`, the
reviewer SHALL run on a model other than the coder's, and the loop SHALL
refuse to start when the product's settings name the same model for
both. The reviewer's model and effort SHALL be pinned as the coder's
are (`coding-loop/FR-022`).

#### Scenario: findings go back {#coding-loop/FR-019/S1}
- **GIVEN** a change whose tasks converged
- **WHEN** the reviewer returns one blocking finding
- **THEN** a repair run's coder receives that finding's file, line, message and fix, and after it converges the reviewer judges again

#### Scenario: the reviewer cannot write {#coding-loop/FR-019/S2}
- **WHEN** the scripted reviewer tries to edit a file in the worktree
- **THEN** the tool call is denied, the worktree is unchanged, and the denial is a run event

#### Scenario: a critical change on one model {#coding-loop/FR-019/S3}
- **GIVEN** a `critical` change and settings naming the same model for coder and reviewer
- **WHEN** the loop starts the change
- **THEN** it refuses naming both settings, and no coder turn ran

### Requirement: `coding-loop/FR-020` — the runner archives and merges a finished change

When the reviewer's verdict passes, the loop SHALL run the commands
`loop: [finish:]` names for the change's radius, archive the change with
`openspec archive` and `mix gatehouse.openspec.lock --write` in one commit
on the run's branch made with `GATEHOUSE_ACTOR=runner`, and land the
branch on the base (`coding-loop/FR-032`).
A rebase conflict, a failing gate after the rebase, or an archive that
`openspec archive` refuses SHALL go to a repair run with a fresh coder
session that holds the conflicting hunks or the findings, graded as any
task. Past `finish_repairs` (default 1) the change SHALL park with an ask
naming the files or findings, and leave the base unchanged. The loop
SHALL push only when the product's settings set `push: true`.

#### Scenario: a finished change {#coding-loop/FR-020/S1}
- **GIVEN** a change whose reviewer passed and whose base has not moved
- **WHEN** the finish runs
- **THEN** the base holds the change's commits and an archive commit, the change is under `openspec/changes/archive/`, the lock is rewritten, and nothing was pushed

#### Scenario: the base moved and conflicts {#coding-loop/FR-020/S2}
- **GIVEN** a commit on the base touching the same lines as the change
- **WHEN** the finish rebases
- **THEN** a repair run's coder receives the conflicting hunks, and when its resolution passes the gate the base is fast-forwarded; when it does not, the change parks with an ask naming the files and the base is unchanged

#### Scenario: a finish command fails {#coding-loop/FR-020/S3}
- **GIVEN** a `critical` change and a `finish: [critical:]` command that fails
- **WHEN** the finish runs
- **THEN** the failure goes to a repair run as the reviewer's findings do, and nothing is archived

### Requirement: `coding-loop/FR-032` — a branch lands on the base one at a time

Landing a branch on the base SHALL, holding the repository's merge lock,
rebase the branch on the base, run the finish gate (`coding-loop/FR-021`)
on it, fast-forward the base to it, and
record the new head with the tree hash the gate passed on. Branches SHALL
land in the order they asked for the lock. A rebase conflict or a failing
gate SHALL leave the base unchanged and hand the conflicting hunks or the
findings back to the caller.

#### Scenario: two landings at once {#coding-loop/FR-032/S1}
- **GIVEN** two changes whose reviewers pass in the same minute
- **WHEN** both finishes land
- **THEN** the second rebases on the base the first fast-forwarded, and its gate runs after that rebase

#### Scenario: a red gate after the rebase {#coding-loop/FR-032/S2}
- **WHEN** the finish gate fails on a rebased branch
- **THEN** the base is unchanged, no head is recorded, and the caller holds the findings

### Requirement: `coding-loop/FR-026` — the runner owns the worktrees and branches it made

After the finish fast-forwards the base, the loop SHALL remove the run's
worktree and delete its branch. A parked run SHALL keep both, so `--from`
continues it. `mix lagrange.loop gc` SHALL remove worktrees and branches
of runs that ended and are merged or abandoned, and of `loop/` branches
already reachable from the base, and SHALL never touch a parked run, a
live run, or a branch the loop did not make. `--dry-run` SHALL print what
it would remove. A run whose runner died SHALL be reported by `gc` as
interrupted and left in place.

#### Scenario: after the merge {#coding-loop/FR-026/S1}
- **WHEN** a change's finish fast-forwards the base
- **THEN** `git worktree list` no longer shows the run's worktree and its `loop/` branch is gone

#### Scenario: gc leaves a parked run {#coding-loop/FR-026/S2}
- **GIVEN** one merged run, one parked run and a person's branch `fix-x`
- **WHEN** a person runs `gc`
- **THEN** only the merged run's worktree and branch are removed

#### Scenario: a runner that died {#coding-loop/FR-026/S3}
- **GIVEN** a run whose state is running and whose runner process is gone
- **WHEN** a person runs `gc --dry-run`
- **THEN** it names the run as interrupted and removes nothing

## MODIFIED Requirements

### Requirement: `coding-loop/FR-021` — the loop refuses to spend on a start that cannot finish

Before the first coder turn of a change, the loop SHALL check and refuse,
naming each failed check: the change fails `openspec validate --strict`;
the base ref is missing; a tool the product's settings name is missing;
the coder's environment holds a variable matching the product's
`forbidden_env` patterns; the loop's database is unreachable; a
`critical` change whose `finish: [critical:]` names no
`mix gatehouse.mutate` command; the base is red. The base SHALL count as
green when the loop recorded its head (`coding-loop/FR-032`), and
otherwise when the finish gate (default `prepush`) passes on the head in
a scratch worktree.
A refusal SHALL spend no coder turn and SHALL be a run event.

#### Scenario: a credential in the environment {#coding-loop/FR-021/S1}
- **GIVEN** `forbidden_env: ["PROD_*"]` and `PROD_DATABASE_URL` set
- **WHEN** a person runs a change
- **THEN** the loop refuses naming the variable, not its value, and no coder turn ran

#### Scenario: a red base {#coding-loop/FR-021/S2}
- **WHEN** the base head is not recorded and the finish gate fails on it before any task
- **THEN** the loop refuses naming the gate's findings, so no coder repairs what it did not break

#### Scenario: a critical change without mutants {#coding-loop/FR-021/S3}
- **GIVEN** `finish: [critical: ["mix gatehouse.openspec.check"]]`
- **WHEN** a person runs a `critical` change
- **THEN** the loop refuses naming `finish: [critical:]`, and no coder turn ran

#### Scenario: a recorded base {#coding-loop/FR-021/S4}
- **GIVEN** a base whose head the loop recorded when it landed a change
- **WHEN** a person runs a change
- **THEN** no scratch worktree is graded, and the first coder turn starts
