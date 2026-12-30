## REMOVED Requirements

### Requirement: `testing/FR-1344` - an actor's commit is the gate

**Reason**: The gate now runs for every commit, a person's included, so the title and scenario S5 name the opposite of the rule.

**Migration**: The requirement returns below under the same id with its new title; S1 to S4 are unchanged.

## ADDED Requirements

### Requirement: `testing/FR-1344` - every commit is the gate

For every commit, with or without a `GATEHOUSE_ACTOR`, the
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
<short>`, a red one refuses it as above. An `environment` end SHALL record no
verdict and name the cause; with `GATEHOUSE_ACTOR` of `agent`, `runner`
or `orchestrator` it SHALL refuse the commit with exit 75, and with no
actor (a person's commit) the commit SHALL proceed with a warning naming
the cause and the run's log. A timeout, a signal or an exit 0 with no
green verdict on the tree SHALL be treated as an `environment` end.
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

#### Scenario: a person's red commit is refused {#testing/FR-1344/S5}
- **GIVEN** the checkout of S1
- **WHEN** `git commit` runs with no `GATEHOUSE_ACTOR`
- **THEN** no commit is made, the output names the step and `lib/bad.ex`, and the record holds a `failed` verdict on the staged tree

#### Scenario: a person's commit passes an unjudged run {#testing/FR-1344/S6}
- **GIVEN** the checkout of S2 whose precommit run ends `environment`
- **WHEN** `git commit` runs with no `GATEHOUSE_ACTOR`
- **THEN** the commit is made, the output names the `environment` end and the run's log, and the record holds no verdict on the commit's tree
