## MODIFIED Requirements

### Requirement: `testing/FR-1033` - the commit gate runs beside the agent

A commit in a gated checkout made with no `GATEHOUSE_ACTOR` SHALL be
made without waiting for the gate. The gate SHALL run on the new commit
in the background and record a verdict keyed by the commit's tree hash,
in the one record the hand-back and the land step also read. A commit
made with `GATEHOUSE_ACTOR` set is judged inside the commit
(`testing/FR-1344`); its tree then holds a verdict and the background
gate SHALL start nothing for it. A further commit on top of a commit
whose verdict is red SHALL be refused, naming the red commit, its failed
steps and the first finding of each. The `readonly`, `test_integrity`
and contract guards SHALL still run before a commit with no actor, with
`GATEHOUSE_ACTOR=agent`; for a commit with an actor they run as steps of
the gate inside the commit. When the coding loop drives the session, the
background gate SHALL NOT start, since the loop runs the gate itself.

#### Scenario: a commit returns at once {#testing/FR-1033/S1}
- **GIVEN** a fixture checkout with the plugin's hooks and a gate whose one step sleeps 30 s
- **WHEN** a session with no `GATEHOUSE_ACTOR` runs `git commit`
- **THEN** the commit exists within 5 s, and within 60 s a verdict for that commit is recorded as `ok`

#### Scenario: committing over a red verdict {#testing/FR-1033/S2}
- **GIVEN** the checkout of S1 whose last commit's recorded verdict failed `format` on `lib/a.ex`
- **WHEN** the agent runs `git commit` again
- **THEN** the hook refuses it, naming the red commit, `format` and `lib/a.ex`

#### Scenario: a guard still runs first {#testing/FR-1033/S3}
- **GIVEN** the checkout of S1 and a staged edit to a file a `readonly` row protects
- **WHEN** a session with no `GATEHOUSE_ACTOR` runs `git commit`
- **THEN** no commit is made, the refusal names the file and `readonly`, and the step saw `GATEHOUSE_ACTOR=agent`

#### Scenario: the loop drives the session {#testing/FR-1033/S4}
- **GIVEN** the checkout of S1 with `GATEHOUSE_LOOP` set in the session's environment
- **WHEN** the agent runs `git commit`
- **THEN** the commit is made, and no background gate starts for it

## ADDED Requirements

### Requirement: `testing/FR-1344` - an actor's commit is the gate

When `GATEHOUSE_ACTOR` is `agent`, `runner` or `orchestrator`, the
`pre-commit` hook SHALL, after it formats the staged files, run the
`precommit` steps on the staged tree (`git write-tree` of the index the
commit uses) with that actor, through the input keys of `testing/FR-1343`.
It SHALL run them in the checkout when the working tree hash equals the
staged tree, and otherwise in a shadow worktree checked out at the staged
tree, so an unstaged edit never reaches the verdict. It SHALL append the
verdict, keyed by the staged tree, to the verdict record of
`testing/FR-1033`. On a red verdict the hook SHALL refuse the commit and
print each failed step, its first finding, its fix and the path of the
run's log; on a green or warned one the commit SHALL proceed. When the
record already holds a verdict on the staged tree, the hook SHALL use it:
a green one passes the commit and prints `precommit: passed on tree
<short>`, a red one refuses it as above. An `environment` end SHALL refuse
the commit with exit 75 and name the cause, and SHALL record no verdict.
`mix precommit` SHALL remain a run of the same steps on the working tree,
writing the same keys and verdict.

#### Scenario: a red step refuses the commit {#testing/FR-1344/S1}
- **GIVEN** a fixture checkout with the gatehouse hooks whose precommit has a step that fails on `lib/bad.ex`, and `lib/bad.ex` staged
- **WHEN** `git commit` runs with `GATEHOUSE_ACTOR=agent`
- **THEN** no commit is made, the output names the step and `lib/bad.ex`, and the record holds a `failed` verdict on the staged tree

#### Scenario: a green commit records its verdict {#testing/FR-1344/S2}
- **GIVEN** the checkout of S1 with `lib/bad.ex` fixed and staged
- **WHEN** `git commit` runs with `GATEHOUSE_ACTOR=agent`
- **THEN** the commit is made and the record holds an `ok` verdict on its tree, and `mix gatehouse.lane.push`'s check of HEAD's verdict passes

#### Scenario: a dry run makes the commit cheap {#testing/FR-1344/S3}
- **GIVEN** the checkout of S2 with a further edit, all of it staged, and a green `mix precommit` on that tree
- **WHEN** `git commit` runs with `GATEHOUSE_ACTOR=agent`
- **THEN** the hook prints `precommit: passed on tree <short>` and runs no step

#### Scenario: an unstaged edit does not reach the verdict {#testing/FR-1344/S4}
- **GIVEN** the checkout of S2 with a good edit to `lib/a.ex` staged and a breaking edit to `lib/a.ex` left unstaged
- **WHEN** `git commit` runs with `GATEHOUSE_ACTOR=agent`
- **THEN** the steps run in a shadow worktree at the staged tree, the commit is made, and the verdict is `ok` on the commit's tree

#### Scenario: a person's commit runs no step {#testing/FR-1344/S5}
- **GIVEN** the checkout of S1
- **WHEN** `git commit` runs with no `GATEHOUSE_ACTOR`
- **THEN** the hook formats the staged files, runs no precommit step and the commit is made
