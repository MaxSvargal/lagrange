## ADDED Requirements

### Requirement: `coding-loop/FR-10158` - a landed commit carrying an open task starts the run on it

`mix lagrange.loop run CHANGE` SHALL NOT refuse CHANGE because a commit on `origin/main` carries one of its open tasks
(`coding-loop/FR-10011`, `coding-loop/FR-10024`). The run SHALL start, and the prompt of each of its coder turns SHALL
name, under its notes, each such commit by its short sha, its subject and its task ids, and SHALL tell the coder to
finish that task on top of it, or to tick it with its records when its work is complete, and not to redo it.
`mix gatehouse.lane.new --change` keeps the refusal of `coding-loop/FR-10011`.

#### Scenario: a partial commit on main gives a note, not a refusal {#coding-loop/FR-10158/S1}
- **GIVEN** `main` holds a commit changing `lib/a.ex`, subject ending `(partial)`, with `Change: fix-it` and `Task: 1.1`, and 1.1 is open in `fix-it`'s `tasks.md`
- **WHEN** the start reader runs for `fix-it`
- **THEN** it refuses nothing, continues no branch, and its one note names the commit's short sha, `(partial)`, task 1.1, "finish that task" and "tick it with its records"

#### Scenario: two commits carrying an open gates task each get a note {#coding-loop/FR-10158/S2}
- **GIVEN** `main` holds two commits changing code with `Change: fix-it` and `Task: 1.1`, and 1.1 is open
- **WHEN** the start reader runs for `fix-it`
- **THEN** it refuses nothing and its two notes name both short shas

#### Scenario: the run starts and its prompt names the commit {#coding-loop/FR-10158/S3}
- **GIVEN** a product whose `origin/main` holds a commit `c 1.1: part of it (partial)` with `Change: c` and `Task: 1.1`, and 1.1 is open
- **WHEN** `mix lagrange.loop run c` runs with its preflight
- **THEN** the run starts and the first coder prompt names the commit's short sha and "finish that task"

### Requirement: `coding-loop/FR-10159` - a hand-back that cannot land is continued by the run

A hand-back branch of `coding-loop/FR-10011` SHALL refuse `mix lagrange.loop run CHANGE` only while it can land: while
git's text merge of its head into `origin/main`, no merge driver run, has no conflict. When every hand-back carrying
CHANGE conflicts with `origin/main`, the run SHALL start from the newest of them (by its head's committer time) unless
`--from` names CHANGE's branch, its prompt SHALL name that hand-back with its short head, and the base merge before its
first task SHALL bring `main` into it, so the conflict is resolved in the run (`coding-loop/FR-470`) or at its landing
(`coding-loop/FR-641`) and the hand-back's work is kept. A refusal names only the hand-backs that can land.

#### Scenario: a conflicting hand-back is continued, one that can land refuses {#coding-loop/FR-10159/S1}
- **GIVEN** `origin` holds `lane/fix-old` and the newer `lane/fix-new`, each with `Change: fix-it` and each changing `lib/a.ex`, which `main` changed after them
- **WHEN** the start reader runs for `fix-it`, then `lane/fix-clean` with `Change: fix-it` that merges cleanly is pushed and it runs again
- **THEN** the first run refuses nothing, continues from `origin/lane/fix-new` and notes `lane/fix-new` with its short head and "conflicts with main"; the second refuses naming `mix lagrange.ship lane/fix-clean` and not `lane/fix-new`, and continues nothing

#### Scenario: the run starts from the conflicting hand-back {#coding-loop/FR-10159/S2}
- **GIVEN** a product under `standing: [base_moved: :merge]` whose `origin` holds `lane/c-1` with `Change: c` changing `lib/app.ex`, which `main` changed after it
- **WHEN** `mix lagrange.loop run c` runs with its preflight and the merge turn resolves the conflict
- **THEN** the run converges, a coder prompt names "continues the hand-back lane/c-1", and the run's branch holds the head of `lane/c-1`
