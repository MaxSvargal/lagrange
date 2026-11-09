Freeze reason: these requirements replace a hand-run orchestrator step,
an unrun gate tier (T4) and a foreground hook; none adds a step to the
commit path.

## ADDED Requirements

### Requirement: `testing/FR-1033` - the commit gate runs beside the agent

A commit in a gated checkout SHALL be made without waiting for the
gate. The gate SHALL run on the new commit in the background and record
a verdict keyed by the commit's tree hash, in the one record the
hand-back and the land step also read. A further commit on top of a
commit whose verdict is red SHALL be refused, naming the red commit, its
failed steps and the first finding of each. The `readonly`,
`test_integrity` and contract guards SHALL still run before the commit
with `GATEHOUSE_ACTOR` set. When the coding loop drives the session, the
background gate SHALL NOT start, since the loop runs the gate itself.

#### Scenario: a commit returns at once {#testing/FR-1033/S1}
- **GIVEN** a fixture checkout with the plugin's hooks and a gate whose one step sleeps 30 s
- **WHEN** an agent runs `git commit`
- **THEN** the commit exists within 5 s, and within 60 s a verdict for that commit is recorded as `ok`

#### Scenario: committing over a red verdict {#testing/FR-1033/S2}
- **GIVEN** the checkout of S1 whose last commit's recorded verdict failed `format` on `lib/a.ex`
- **WHEN** the agent runs `git commit` again
- **THEN** the hook refuses it, naming the red commit, `format` and `lib/a.ex`

#### Scenario: a guard still runs first {#testing/FR-1033/S3}
- **GIVEN** the checkout of S1 and a staged edit to a file a `readonly` row protects
- **WHEN** the agent runs `git commit`
- **THEN** no commit is made, the refusal names the file and `readonly`, and the step saw `GATEHOUSE_ACTOR=agent`

#### Scenario: the loop drives the session {#testing/FR-1033/S4}
- **GIVEN** the checkout of S1 with `GATEHOUSE_LOOP` set in the session's environment
- **WHEN** the agent runs `git commit`
- **THEN** the commit is made, and no background gate starts for it

### Requirement: `testing/FR-1034` - a lane ends with a trial merge

`mix gatehouse.handback` SHALL refuse a checkout with uncommitted or
untracked work, naming the paths. Otherwise it SHALL merge the base
branch into a throwaway worktree of the lane's head, run the whole-tree
checks there, record the verdict under the merged tree's hash in the
verdict record and remove the throwaway worktree.

#### Scenario: uncommitted work {#testing/FR-1034/S1}
- **GIVEN** a lane worktree with a modified tracked file `lib/a.ex`
- **WHEN** `mix gatehouse.handback` runs
- **THEN** it exits non-zero, naming `lib/a.ex`, and merges nothing

#### Scenario: a break only the merge shows {#testing/FR-1034/S2}
- **GIVEN** a lane that calls a function the base has since removed, each branch green alone
- **WHEN** `mix gatehouse.handback` runs
- **THEN** it exits non-zero, naming the compile error from the merged tree, and the lane's worktree is unchanged

#### Scenario: a clean merge {#testing/FR-1034/S3}
- **GIVEN** a lane whose merge with the base passes every whole-tree check
- **WHEN** `mix gatehouse.handback` runs
- **THEN** it exits 0, the verdict is recorded under the merged tree's hash, and no throwaway worktree remains

### Requirement: `testing/FR-1035` - a checkout runs its own agent hooks

A Lagrange checkout SHALL carry agent settings that enable its own
plugin hooks. An agent's write to a change's `contract.yaml` SHALL be
refused with a message naming the SCR template. A session started in a
checkout that differs from the session's project directory SHALL be told
so at start, with the checkout's path.

#### Scenario: a contract write {#testing/FR-1035/S1}
- **GIVEN** a Lagrange checkout with its settings and an agent session
- **WHEN** the agent writes `openspec/changes/x/contract.yaml`
- **THEN** the write is refused, and the message names `openspec/templates/scr.md`

#### Scenario: another repository's session {#testing/FR-1035/S2}
- **GIVEN** a session whose project directory is another repository and whose working directory is a Lagrange worktree
- **WHEN** the session starts
- **THEN** the start context names both paths and says Lagrange's hooks are not active

### Requirement: `testing/FR-1036` - a lane's brief comes from its change

`mix gatehouse.brief --change <id>` SHALL print, for the contexts the
change's tasks and impact name, what `Gatehouse.Brief` prints for one
context, plus the doc rules whose paths those contexts hold. It SHALL
print nothing about other contexts.

#### Scenario: a one-context change {#testing/FR-1036/S1}
- **GIVEN** a fixture change whose tasks name only `packages/lagrange_kernel/lib/lagrange/outbox.ex`
- **WHEN** `mix gatehouse.brief --change fixture` runs
- **THEN** it prints the outbox context's layer, exports, resources and test command, and no other context's name
